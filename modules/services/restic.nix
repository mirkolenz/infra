# Each machine backs up to its own repositories on the REST server of the homelab and in the S3 bucket.
# It prunes them itself, so no other machine needs its password.
{ lib, ... }:
let
  # `mkSchedule` translates hours and a minute into the options of the platform.
  restic =
    { mkSchedule, pruneArgs }:
    { config, ... }:
    let
      targets = lib.filterAttrs (_: target: target.enable) config.custom.restic;
      op = config.services.onepassword-secrets;
      inherit (config.networking) hostName;

      common = {
        passwordFile = op.secretPaths.resticPassword;
        environmentFile = op.templatePaths.resticEnv;
        initialize = true;
      };

      backup = common // {
        extraBackupArgs = [
          "--retry-lock 1h"
          "--exclude-caches"
        ];
      };

      # A separate job, so a slow or failed check does not affect the backups.
      # It runs between them, as its lock makes them wait.
      # No backup may outlive 90 days, see the README of the homelab before extending this.
      prune =
        common
        // pruneArgs
        // mkSchedule [ 15 ] 15
        // {
          pruneOpts = [
            "--retry-lock 1h"
            # former paths would otherwise never expire
            "--group-by host"
            "--keep-within-hourly 24h"
            "--keep-within-daily 7d"
            "--keep-within-weekly 42d"
            # the default leaves up to 5% of the deleted data in the repository
            "--max-unused 0"
          ];
          checkOpts = [
            "--retry-lock 1h"
            "--with-cache"
            "--read-data-subset 1%"
          ];
        };
    in
    {
      options.custom.restic = lib.mkOption {
        default = { };
        description = "Targets that this machine backs up to, each with the jobs `<name>` and `<name>-prune`.";
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              enable = lib.mkEnableOption "the jobs of this target";

              repository = lib.mkOption {
                type = lib.types.str;
                description = "Repository of this machine at the target.";
              };

              hours = lib.mkOption {
                type = lib.types.listOf (lib.types.ints.between 0 23);
                default = lib.range 0 23;
                description = "Hours at which the backup runs.";
              };

              minute = lib.mkOption {
                type = lib.types.ints.between 0 59;
                default = 0;
                description = "Minute of these hours at which the backup runs.";
              };

              settings = lib.mkOption {
                type = lib.types.deferredModule;
                default = { };
                description = "Options of the backup job in `services.restic.backups`, such as its paths.";
              };
            };
          }
        );
      };

      config = {
        custom.restic = {
          local.repository = "rest:https://restic.lenz.casa/mirkolenz/${hostName}";
          offsite.repository = "s3:https://s3.eu-central-2.wasabisys.com/mirkolenz-restic/${hostName}";
        };

        services.restic.backups = lib.concatMapAttrs (name: target: {
          ${name} = _: {
            imports = [
              (backup // mkSchedule target.hours target.minute // { inherit (target) repository; })
              target.settings
            ];
          };
          "${name}-prune" = prune // {
            inherit (target) repository;
          };
        }) targets;

        services.onepassword-secrets = lib.mkIf (targets != { }) {
          secrets = {
            resticPassword.reference = "op://NixOS/Restic ${hostName}/credential";
            resticRestPassword.reference = "op://NixOS/Restic/rest-password";
            resticS3AccessKeyId.reference = "op://NixOS/Restic/s3-access-key-id";
            resticS3SecretAccessKey.reference = "op://NixOS/Restic/s3-secret-access-key";
          };
          templates.resticEnv = {
            path = "resticEnv";
            mode = "0400";
            services = map (name: "restic-backups-${name}") (lib.attrNames config.services.restic.backups);
            content = ''
              RESTIC_REST_USERNAME=mirkolenz
              RESTIC_REST_PASSWORD=${op.placeholder.resticRestPassword}
              AWS_ACCESS_KEY_ID=${op.placeholder.resticS3AccessKeyId}
              AWS_SECRET_ACCESS_KEY=${op.placeholder.resticS3SecretAccessKey}
            '';
          };
        };
      };
    };
in
{
  flake.modules.nixos.default = restic {
    pruneArgs.createWrapper = false;
    mkSchedule = hours: minute: {
      timerConfig = {
        OnCalendar = "${lib.concatMapStringsSep "," toString hours}:${toString minute}";
        Persistent = true;
      };
    };
  };
  flake.modules.darwin.default = {
    imports = [
      (restic {
        pruneArgs = { };
        mkSchedule = hours: minute: {
          interval = map (Hour: {
            inherit Hour;
            Minute = minute;
          }) hours;
        };
      })
    ];

    # macOS names snapshots by the second, so both backups must not create one at once
    custom.restic.offsite.minute = lib.mkDefault 30;
  };
}
