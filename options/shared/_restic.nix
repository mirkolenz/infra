{ config, lib, ... }:
let
  cfg = config.services.restic;
  op = config.services.onepassword-secrets;
  item = "op://NixOS/${cfg.onepassword.item}";

  mkJobOption =
    description:
    lib.mkOption {
      type = lib.types.deferredModule;
      default = { };
      description = "Options of `services.restic.backups.<name>` for ${description}.";
    };

  # the other job of the repository may hold its lock
  retryLock = "--retry-lock 1h";
in
{
  options.custom.backups = lib.mkOption {
    default = { };
    description = ''
      Restic repositories, each with a job `<name>` for the backup and a job `<name>-prune` for its retention and check,
      so a long check does not delay the backups.
      Both wait up to an hour for the lock of the other one, everything else about the backup job is up to `backup`.
    '';
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          common = mkJobOption "both jobs, such as the repository";
          backup = mkJobOption "the backup job, such as the paths and the schedule";
          prune = mkJobOption "the prune job, such as the schedule";
          keepWithin = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            default = {
              hourly = "24h";
              daily = "7d";
              weekly = "42d";
            };
            description = ''
              Durations of the `--keep-within-*` options of `restic forget`, relative to the latest snapshot.
              The prune job deletes all other snapshots of the host, regardless of their paths.
            '';
          };
        };
      }
    );
  };

  options.services.restic = {
    onepassword.item = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "Item in the NixOS vault containing the shared S3 repository and credentials.";
    };

    backups = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { config, ... }:
          {
            options.onepassword.enable = lib.mkEnableOption "the S3 repository in services.restic.onepassword.item";

            config = lib.mkIf config.onepassword.enable {
              repositoryFile = op.secretPaths.resticRepository;
              passwordFile = op.secretPaths.resticPassword;
            };
          }
        )
      );
    };
  };

  # functions, since a submodule takes plain attributes for its options without `imports`
  config.services.restic.backups = lib.concatMapAttrs (name: repository: {
    ${name} = _: {
      imports = [
        repository.common
        repository.backup
      ];
      extraBackupArgs = [ retryLock ];
    };
    "${name}-prune" = _: {
      imports = [
        repository.common
        repository.prune
      ];
      # grouped by host only, since snapshots of former paths would otherwise never expire
      pruneOpts = [
        retryLock
        "--group-by host"
      ]
      ++ lib.mapAttrsToList (unit: duration: "--keep-within-${unit} ${duration}") repository.keepWithin;
      checkOpts = [
        retryLock
        "--with-cache"
        "--read-data-subset 5%"
      ];
    };
  }) config.custom.backups;

  config.services.onepassword-secrets =
    lib.mkIf (lib.any (backup: backup.onepassword.enable) (lib.attrValues cfg.backups))
      {
        secrets = {
          resticRepository.reference = "${item}/repository";
          resticPassword.reference = "${item}/credential";
          resticAccessKeyId.reference = "${item}/access-key-id";
          resticSecretAccessKey.reference = "${item}/secret-access-key";
        };
        # OpNix substitutes literally, so render data instead of a shell script.
        templates.resticAws = {
          path = "resticAws";
          mode = "0400";
          content = ''
            [default]
            aws_access_key_id = ${op.placeholder.resticAccessKeyId}
            aws_secret_access_key = ${op.placeholder.resticSecretAccessKey}
          '';
        };
      };
}
