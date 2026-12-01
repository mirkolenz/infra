{
  configurations.darwin.mirkos-macbook.module =
    { config, lib, ... }:
    let
      op = config.services.onepassword-secrets;
      inherit (config.custom.user) login;
      hm = config.home-manager.users.${login};
      home = hm.home.homeDirectory;
      repo = {
        skipMeteredNetworks = true;
        repositoryFile = op.secretPaths.resticRepository;
        passwordFile = op.secretPaths.resticPassword;
        environmentFile = op.templatePaths.resticEnv;
      };
    in
    # disabled until the 1Password items and the repository exist
    lib.mkIf false {
      services.onepassword-secrets = {
        secrets = {
          resticRepository.reference = "op://NixOS/Mirkos MacBook Restic/repository";
          resticPassword.reference = "op://NixOS/Mirkos MacBook Restic/credential";
          resticAccessKeyId.reference = "op://NixOS/Mirkos MacBook Restic/access-key-id";
          resticSecretAccessKey.reference = "op://NixOS/Mirkos MacBook Restic/secret-access-key";
        };
        templates.resticEnv = {
          path = "resticEnv";
          content = ''
            AWS_ACCESS_KEY_ID=${op.placeholder.resticAccessKeyId}
            AWS_SECRET_ACCESS_KEY=${op.placeholder.resticSecretAccessKey}
          '';
        };
      };

      services.restic.backups = {
        offsite = repo // {
          initialize = true;
          inhibitsSleep = true;
          apfsSnapshot = true;
          paths = [
            hm.xdg.userDirs.projects
            hm.custom.privateProjects
            hm.xdg.userDirs.documents
            "${home}/Knowledge-Base"
            "${home}/Windows"
          ];
          exclude = config.custom.backupIgnores;
        };

        # prune and check daily, since the backup runs hourly
        offsite-prune = repo // {
          interval = [
            {
              Hour = 12;
              Minute = 30;
            }
          ];
          pruneOpts = [
            "--retry-lock 1h"
            "--keep-hourly 24"
            "--keep-daily 7"
            "--keep-weekly 4"
            "--keep-monthly 12"
            "--keep-yearly 3"
          ];
          checkOpts = [
            "--retry-lock 1h"
            "--with-cache"
            "--read-data-subset 5%"
          ];
        };
      };
    };
}
