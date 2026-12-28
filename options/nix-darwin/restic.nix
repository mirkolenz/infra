# The NixOS `services.restic.backups` interface on darwin, reusing its options.
# The launchd `interval` replaces the systemd `timerConfig`, as `nix.gc.interval` does for `nix.gc.dates`.
{
  config,
  lib,
  lib',
  pkgs,
  modulesPath,
  ...
}:
let
  cfg = config.services.restic.backups;

  nixosOption =
    (import (pkgs.path + "/nixos/modules/services/backup/restic.nix") {
      inherit config lib pkgs;
      # only types timerConfig, which darwin ignores
      utils.systemdUtils.unitOptions.unitOption = lib.types.anything;
    }).options.services.restic.backups;

  launchdTypes = import "${modulesPath}/launchd/types.nix" { inherit config lib; };

  cacheDir = name: "/private/var/cache/restic-backups-${name}";
  logFile = name: "/private/var/log/restic-backups-${name}.log";

  hasPaths = backup: backup.paths != null && backup.paths != [ ];
  isFileBackup = backup: hasPaths backup || backup.dynamicFilesFrom != null;
  isCommandBackup = backup: backup.command != [ ];

  # Like the nixpkgs wrapper, source only trusted environment files.
  mkEnvironment =
    name: backup:
    let
      rcloneRemoteName = lib.elemAt (lib.splitString ":" backup.repository) 1;
      toRcloneVal = v: if lib.isBool v then lib.boolToString v else v;
      mapRclone =
        toName: attrs:
        lib.mapAttrs' (n: v: lib.nameValuePair (toName n) (toRcloneVal v)) (lib.defaultTo { } attrs);
      variables = lib.filterAttrs (_: v: v != null) (
        {
          RESTIC_PASSWORD_FILE = backup.passwordFile;
          RESTIC_REPOSITORY = backup.repository;
          RESTIC_REPOSITORY_FILE = backup.repositoryFile;
          RESTIC_CACHE_DIR = if backup.noCache then null else cacheDir name;
          RESTIC_PROGRESS_FPS = lib.mapNullable toString backup.progressFps;
          RCLONE_CONFIG = backup.rcloneConfigFile;
        }
        // lib.optionalAttrs backup.onepassword.enable {
          AWS_SHARED_CREDENTIALS_FILE = config.services.onepassword-secrets.templatePaths.resticAws;
        }
        // mapRclone (
          n: "RCLONE_" + lib.toUpper (lib.replaceStrings [ "-" ] [ "_" ] n)
        ) backup.rcloneOptions
        // mapRclone (n: "RCLONE_CONFIG_" + lib.toUpper "${rcloneRemoteName}_${n}") backup.rcloneConfig
      );
    in
    ''
      set -a
      ${lib.toShellVars variables}
      ${lib.optionalString (
        backup.environmentFile != null
      ) "source ${lib.escapeShellArg backup.environmentFile}"}
      set +a
    '';

  mkResticCmd =
    backup:
    toString (
      [ (lib.getExe backup.package) ]
      ++ map (arg: "-o ${arg}") backup.extraOptions
      ++ lib.optional backup.noCache "--no-cache"
    );

  mkScript =
    name: backup:
    let
      resticCmd = mkResticCmd backup;
      fileBackup = isFileBackup backup;
      commandBackup = isCommandBackup backup;
      # fixed, so the snapshot paths and thus the parent detection of restic stay stable
      runtimeDir = "/private/var/run/restic-backups-${name}";
      mnt = "${runtimeDir}/snapshot";
      # restic matches anchored patterns against the absolute path, which includes the mount point
      exclude = map (p: if backup.apfsSnapshot && lib.hasPrefix "/" p then mnt + p else p) backup.exclude;
      excludeFile = pkgs.writeText "exclude-patterns" (lib.concatLines exclude);
      backupArgs =
        backup.extraBackupArgs
        ++ lib.optionals fileBackup (
          [ ''--files-from="$files"'' ] ++ lib.optional (exclude != [ ]) "--exclude-file=${excludeFile}"
        )
        ++ lib.optionals commandBackup ([ "--stdin-from-command=true --" ] ++ backup.command);
      cleanupCommand = lib.optionalString (
        backup.backupCleanupCommand != null
      ) "${pkgs.writeScript "backupCleanupCommand" backup.backupCleanupCommand}";
      # 143 is a stop of launchd
      notifyCommand = lib.optionalString config.custom.notify.enable ''
        if [ "$status" -ne 0 ] && [ "$status" -ne 143 ]; then
          tail -n 10 ${logFile name} | ${lib.getExe config.custom.notify.publish} restic-backups-${name}
        fi
      '';
    in
    pkgs.writeShellScript "restic-backups-${name}" (
      lib.concatLines (
        [
          "set -euo pipefail"
          (mkEnvironment name backup)
          # Waiting on restic as a job lets the trap forward a stop of launchd right away,
          # bash would defer it until a foreground job finishes.
          # restic exits gracefully and releases its lock before the cleanup unmounts the snapshot.
          # The cleanup only acts on the files and snapshot that exist, it leaves the mount point to unmount it,
          # and continues after errors, a failed unmount must not keep the snapshot.
          ''
            run() {
              "$@" &
              restic=$!
              wait "$restic"
            }

            stop() {
              if [ -n "''${restic-}" ]; then
                kill -TERM "$restic" 2> /dev/null || :
                wait "$restic" || :
              fi

              exit 143
            }

            cleanup() {
              status=$?
              set +e

              if [ -n "''${files-}" ]; then
                rm -f "$files"
              fi

              if [ -n "''${snapshot-}" ]; then
                cd /
                /sbin/umount ${mnt}
                /usr/bin/tmutil deletelocalsnapshots "$snapshot" > /dev/null
              fi

              ${cleanupCommand}
              ${notifyCommand}
            }

            trap stop TERM
            trap cleanup EXIT
          ''
        ]
        ++ lib.optional backup.skipMeteredNetworks ''
          if ! ${lib.getExe pkgs.unmetered-network}; then
            echo "Skipping the backup, the network is offline, metered or in Low Data Mode"
            exit 0
          fi
        ''
        ++ lib.optional backup.inhibitsSleep "/usr/bin/caffeinate -i -w $$ &"
        ++ lib.optional fileBackup "files=$(mktemp)"
        ++ lib.optional (
          backup.backupPrepareCommand != null
        ) "${pkgs.writeScript "backupPrepareCommand" backup.backupPrepareCommand}"
        ++ lib.optional backup.initialize ''
          ${resticCmd} cat config --no-lock > /dev/null || {
            status=$?
            if [ "$status" -eq 10 ]; then
              ${resticCmd} init
            else
              exit "$status"
            fi
          }
        ''
        ++ lib.optional (hasPaths backup) ''printf '%s\n' ${lib.escapeShellArgs backup.paths} >> "$files"''
        ++ lib.optional (
          backup.dynamicFilesFrom != null
        ) ''${pkgs.writeScript "dynamicFilesFromScript" backup.dynamicFilesFrom} >> "$files"''
        # taken after the prepare command to include its output, relative paths make restic store them from the root
        ++ lib.optional backup.apfsSnapshot ''
          # left mounted by a killed run, macOS purges the unmounted snapshot on its own
          /sbin/umount ${mnt} 2> /dev/null || :
          snapshot=$(/usr/bin/tmutil localsnapshot)
          snapshot=''${snapshot##* }
          # the mount has the mode of the volume, so the private parent keeps other processes from bypassing TCC with it
          install -d -m 0700 ${runtimeDir} ${mnt}
          /sbin/mount_apfs -o rdonly,nobrowse -s "com.apple.TimeMachine.$snapshot.local" /System/Volumes/Data ${mnt}
          paths=$(< "$files")
          while IFS= read -r path; do
            echo "''${path#/}"
          done <<< "$paths" > "$files"
          cd ${mnt}
        ''
        ++ lib.optional (fileBackup || commandBackup) "run ${resticCmd} backup ${toString backupArgs}"
        ++ lib.optionals (backup.pruneOpts != [ ]) [
          "run ${resticCmd} unlock"
          "run ${resticCmd} forget --prune ${toString backup.pruneOpts}"
        ]
        ++ lib.optional backup.runCheck "run ${resticCmd} check ${toString backup.checkOpts}"
      )
    );
in
{
  imports = [
    ../shared/_notify.nix
    ../shared/_restic.nix
  ];

  options.services.restic.backups = lib.mkOption {
    inherit (nixosOption) default description example;
    type = lib.types.attrsOf (
      lib.types.submodule (
        nixosOption.type.nestedTypes.elemType.getSubModules
        ++ [
          {
            options = {
              apfsSnapshot = lib.mkEnableOption ''
                backing up a temporary APFS snapshot of the data volume for a consistent point-in-time state.
                All paths must reside on the data volume, anchored exclude patterns are rebased onto the snapshot
              '';
              skipMeteredNetworks = lib.mkEnableOption ''
                skipping runs when offline or on networks that are metered like hotspots or set to Low Data Mode in the network settings
              '';
              interval = lib.mkOption {
                type = lib.types.nullOr launchdTypes.StartCalendarInterval;
                description = ''
                  The calendar interval at which the job runs, `timerConfig` is ignored on darwin.
                  An hourly one soon catches up on skipped runs, such as by `skipMeteredNetworks`.
                  If null, the job only runs when started with `launchctl kickstart`.
                '';
              };
            };
          }
        ]
      )
    );
  };

  config = {
    # vendored from the NixOS module
    assertions = [
      {
        assertion = cfg == { } || config.custom.fullDiskAccess.enable;
        message = "services.restic.backups requires custom.fullDiskAccess.enable";
      }
    ]
    ++ lib.concatLists (
      lib.mapAttrsToList (
        name: backup:
        map (a: a // { message = "services.restic.backups.${name}: ${a.message}"; }) [
          {
            assertion =
              ((backup.repository == null) != (backup.repositoryFile == null))
              || (backup.environmentFile != null);
            message = "exactly one of repository, repositoryFile or environmentFile should be set";
          }
          {
            assertion = !(isFileBackup backup && isCommandBackup backup);
            message = "cannot do both a command backup and a file backup at the same time.";
          }
          {
            assertion = (backup.passwordFile != null) || (backup.environmentFile != null);
            message = "passwordFile or environmentFile must be set";
          }
          {
            assertion = backup.user == "root";
            message = "user is not supported, only root may execute the shell with Full Disk Access";
          }
          {
            assertion = !backup.apfsSnapshot || isFileBackup backup;
            message = "apfsSnapshot requires a file backup";
          }
        ]
      ) cfg
    );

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
        exec ${mkResticCmd backup} "$@"
      ''
    ) (lib.filterAttrs (_: backup: backup.createWrapper) cfg);

    system.newsyslog = lib.mkIf (cfg != { }) {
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
