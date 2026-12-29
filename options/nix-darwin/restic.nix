# The subset of the NixOS `services.restic.backups` interface that the backups of macOS need.
# Jobs with paths back up a temporary APFS snapshot of the data volume, the others prune and check the repository.
# All of them skip metered networks.
{
  config,
  lib,
  lib',
  pkgs,
  modulesPath,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.services.restic.backups;
  launchdTypes = import "${modulesPath}/launchd/types.nix" { inherit config lib; };
  restic = lib.getExe pkgs.restic;
  logFile = name: "/private/var/log/restic-backups-${name}.log";

  mkEnvironment = name: backup: ''
    set -a
    source ${backup.environmentFile}
    ${lib.toShellVars {
      RESTIC_REPOSITORY = backup.repository;
      RESTIC_PASSWORD_FILE = backup.passwordFile;
      RESTIC_CACHE_DIR = "/private/var/cache/restic-backups-${name}";
    }}
    set +a
  '';

  mkScript =
    name: backup:
    let
      # fixed, so the snapshot paths and thus the parent detection of restic stay stable
      runtimeDir = "/private/var/run/restic-backups-${name}";
      mnt = "${runtimeDir}/snapshot";
      # restic matches anchored patterns against the absolute path, which includes the mount point
      exclude = map (p: if lib.hasPrefix "/" p then mnt + p else p) backup.exclude;
      excludeFile = pkgs.writeText "exclude-patterns" (lib.concatLines exclude);
      # relative to the mount point, so restic stores them from the root
      paths = map (lib.removePrefix "/") backup.paths;
      # restic skips missing paths of a list without failing, unlike those given as arguments
      pathsFile = pkgs.writeText "paths" (lib.concatLines paths);
    in
    pkgs.writeShellScript "restic-backups-${name}" ''
      set -euo pipefail
      ${mkEnvironment name backup}

      # Waiting on restic as a job lets the trap forward a stop of launchd right away,
      # bash would defer it until a foreground job finishes.
      # restic exits gracefully and releases its lock before the cleanup unmounts the snapshot.
      run() {
        ${restic} "$@" &
        restic=$!
        wait "$restic"
        unset restic
      }

      stop() {
        if [ -n "''${restic-}" ]; then
          kill -TERM "$restic" 2> /dev/null || :
          wait "$restic" || :
        fi

        exit 143
      }

      # Only acts on the snapshot if it exists, and leaves the mount point to unmount it.
      # Continues after errors, a failed unmount must not keep the snapshot.
      cleanup() {
        status=$?
        set +e

        if [ -n "''${snapshot-}" ]; then
          cd /
          /sbin/umount ${mnt}
          /usr/bin/tmutil deletelocalsnapshots "$snapshot" > /dev/null
        fi

        ${lib.optionalString config.custom.notify.enable ''
          # 143 is a stop of launchd
          if [ "$status" -ne 0 ] && [ "$status" -ne 143 ]; then
            tail -n 10 ${logFile name} | ${lib.getExe config.custom.notify.publish} restic-backups-${name}
          fi
        ''}
      }

      trap stop TERM
      trap cleanup EXIT

      if ! ${lib.getExe pkgs.unmetered-network}; then
        echo "Skipping this run, the network is offline, metered or in Low Data Mode"
        exit 0
      fi

      /usr/bin/caffeinate -i -w $$ &

      ${lib.optionalString backup.initialize ''
        ${restic} cat config --no-lock > /dev/null || {
          status=$?

          if [ "$status" -eq 10 ]; then
            ${restic} init
          else
            exit "$status"
          fi
        }
      ''}

      ${
        if paths == [ ] then
          ''
            run unlock
            run forget --prune ${toString backup.pruneOpts}
            run check ${toString backup.checkOpts}
          ''
        else
          ''
            # left mounted by a killed run, macOS purges the unmounted snapshot on its own
            /sbin/umount ${mnt} 2> /dev/null || :
            snapshot=$(/usr/bin/tmutil localsnapshot)
            snapshot=''${snapshot##* }
            # the mount has the mode of the volume, so the private parent keeps other processes from bypassing TCC with it
            install -d -m 0700 ${runtimeDir} ${mnt}
            /sbin/mount_apfs -o rdonly,nobrowse -s "com.apple.TimeMachine.$snapshot.local" /System/Volumes/Data ${mnt}
            cd ${mnt}
            run backup ${toString backup.extraBackupArgs} --exclude-file=${excludeFile} --files-from=${pathsFile}
          ''
      }
    '';
in
{
  imports = [ ../shared/_notify.nix ];

  options.services.restic.backups = mkOption {
    default = { };
    description = "Restic jobs, those with paths get a wrapper `restic-<name>` that has access to the repository.";
    type = types.attrsOf (
      types.submodule {
        options = {
          repository = mkOption {
            type = types.str;
            description = "Repository to back up to.";
          };
          passwordFile = mkOption {
            type = types.str;
            description = "File with the encryption password of the repository.";
          };
          environmentFile = mkOption {
            type = types.str;
            description = "Trusted file with the credentials for the repository, which the shell sources.";
          };
          initialize = lib.mkEnableOption "creating the repository if it does not exist";
          paths = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Absolute paths on the data volume to back up, missing ones are skipped.";
          };
          exclude = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Patterns to exclude, anchored ones are rebased onto the snapshot.";
          };
          extraBackupArgs = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Extra arguments of `restic backup`.";
          };
          pruneOpts = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Extra arguments of `restic forget --prune`.";
          };
          checkOpts = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Extra arguments of `restic check`.";
          };
          interval = mkOption {
            type = launchdTypes.StartCalendarInterval;
            description = "Calendar interval at which the job runs, an hourly one soon catches up on skipped runs.";
          };
        };
      }
    );
  };

  config = lib.mkIf (cfg != { }) {
    assertions = [
      {
        assertion = config.custom.fullDiskAccess.enable;
        message = "services.restic.backups requires custom.fullDiskAccess.enable";
      }
    ];

    launchd.daemons = lib.mapAttrs' (
      name: backup:
      lib.nameValuePair "restic-backups-${name}" {
        command = "${config.custom.fullDiskAccess.shell} ${mkScript name backup}";
        serviceConfig = lib'.launchd.schedule backup.interval // {
          # restic finishes its uploads and the cleanup unmounts the snapshot before launchd kills them
          ExitTimeOut = 60;
          StandardOutPath = logFile name;
          StandardErrorPath = logFile name;
        };
      }
    ) cfg;

    environment.systemPackages = lib.mapAttrsToList (
      name: backup:
      pkgs.writeShellScriptBin "restic-${name}" ''
        set -euo pipefail
        ${mkEnvironment name backup}
        exec ${restic} "$@"
      ''
    ) (lib.filterAttrs (_: backup: backup.paths != [ ]) cfg);

    system.newsyslog = {
      enable = true;
      files.restic = map (name: {
        logfilename = logFile name;
        size = "1024";
        # launchd reopens the log on every run, so no process needs a signal
        flags = [
          "Z"
          "N"
        ];
      }) (lib.attrNames cfg);
    };
  };
}
