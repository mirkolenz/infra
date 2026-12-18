{ config, lib, ... }:
let
  cfg = config.services.restic;
  op = config.services.onepassword-secrets;
  item = "op://NixOS/${cfg.onepassword.item}";
in
{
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

  config = lib.mkIf (lib.any (backup: backup.onepassword.enable) (lib.attrValues cfg.backups)) {
    services.onepassword-secrets = {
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
  };
}
