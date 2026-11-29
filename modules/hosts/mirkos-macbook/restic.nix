{
  configurations.darwin.mirkos-macbook.module =
    { config, lib, ... }:
    let
      inherit (config.services.onepassword-secrets) secretPaths;
      repo = {
        skipMeteredNetworks = true;
        repositoryFile = secretPaths.resticRepository;
        passwordFile = secretPaths.resticPassword;
        environmentFile = secretPaths.resticEnv;
      };
    in
    # disabled until the 1Password items and the repository exist
    lib.mkIf false {
      services.onepassword-secrets.secrets = {
        resticRepository.reference = "op://NixOS/Mirkos MacBook Restic/repository";
        resticPassword.reference = "op://NixOS/Mirkos MacBook Restic/credential";
        resticEnv.reference = "op://NixOS/Mirkos MacBook Restic/env";
      };

      services.restic.backups = {
        offsite = repo // {
          initialize = true;
          inhibitsSleep = true;
          apfsSnapshot = true;
          paths = [ config.users.users.${config.custom.user.login}.home ];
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
