# Each machine backs up to its own repositories on the REST server of the homelab and in the S3 bucket.
# It prunes them itself, so no other machine needs its password.
let
  restic =
    pruneSchedule:
    { config, lib, ... }:
    let
      op = config.services.onepassword-secrets;
      inherit (config.networking) hostName;

      local.repository = "rest:https://restic.lenz.casa/mirkolenz/${hostName}";
      offsite.repository = "s3:https://s3.eu-central-2.wasabisys.com/mirkolenz-restic/${hostName}";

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

      # A separate job, so it does not prolong the downtime of services that a backup stops.
      # No backup may outlive 90 days, see the README of the homelab before extending this.
      prune =
        common
        // pruneSchedule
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
      options.custom.restic.enable = lib.mkEnableOption "the backup jobs `local` and `offsite`, which still need their paths";

      config = lib.mkIf config.custom.restic.enable {
        services.restic.backups = {
          local = local // backup;
          local-prune = local // prune;
          offsite = offsite // backup;
          offsite-prune = offsite // prune;
        };

        services.onepassword-secrets = {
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
    createWrapper = false;
    timerConfig = {
      OnCalendar = "12:00";
      Persistent = true;
    };
  };
  flake.modules.darwin.default = restic {
    interval = [
      {
        Hour = 12;
        Minute = 0;
      }
    ];
  };
}
