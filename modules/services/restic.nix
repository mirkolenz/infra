# Each machine backs up to its own repositories on the REST server of the homelab and in the S3 bucket.
# The homelab prunes and checks the repositories of all machines, so the jobs only create snapshots.
let
  restic =
    { config, lib, ... }:
    let
      cfg = config.custom.restic;
      op = config.services.onepassword-secrets;
      inherit (config.networking) hostName;
    in
    {
      options.custom.restic = {
        enable = lib.mkEnableOption "the backup jobs `local` and `offsite`, which still need their paths";
        repositories = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          readOnly = true;
          default = {
            local = "rest:https://restic.lenz.casa/mirkolenz";
            offsite = "s3:https://s3.eu-central-2.wasabisys.com/mirkolenz-restic";
          };
          description = "Parents of the repositories, which are named after the machines.";
        };
      };

      config = lib.mkIf cfg.enable {
        services.restic.backups = lib.mapAttrs (_: parent: {
          repository = "${parent}/${hostName}";
          passwordFile = op.secretPaths.resticPassword;
          environmentFile = op.templatePaths.resticEnv;
          initialize = true;
          extraBackupArgs = [
            "--exclude-caches"
            # the homelab may be pruning the repository
            "--retry-lock 1h"
          ];
        }) cfg.repositories;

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
            services = map (name: "restic-backups-${name}") (lib.attrNames cfg.repositories);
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
  flake.modules.nixos.default = restic;
  flake.modules.darwin.default = restic;
}
