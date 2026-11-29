{
  configurations.nixos.macbook-161.module =
    { config, ... }:
    {
      services.restic.backups.offsite = {
        initialize = true;
        inhibitsSleep = true;
        paths = [ config.users.users.${config.custom.user.login}.home ];
        exclude = config.custom.backupIgnores;
        repositoryFile = config.services.onepassword-secrets.secretPaths.resticRepository;
        passwordFile = config.services.onepassword-secrets.secretPaths.resticPassword;
        environmentFile = config.services.onepassword-secrets.secretPaths.resticEnv;
        timerConfig = {
          OnCalendar = "daily";
          Persistent = true;
        };
        pruneOpts = [
          "--keep-daily 7"
          "--keep-weekly 4"
          "--keep-monthly 12"
          "--keep-yearly 3"
        ];
      };
    };
}
