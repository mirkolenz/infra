{
  configurations.nixos.macbook-161.module =
    { config, ... }:
    {
      services.restic.onepassword.item = "MacBook 161 Restic";
      services.restic.backups.offsite = {
        onepassword.enable = true;
        timerConfig = {
          OnCalendar = "daily";
          Persistent = true;
        };
        initialize = true;
        inhibitsSleep = true;
        paths = [ config.users.users.${config.custom.user.login}.home ];
        exclude = config.custom.backupIgnores;
        pruneOpts = [
          "--keep-daily 7"
          "--keep-weekly 4"
          "--keep-monthly 12"
          "--keep-yearly 3"
        ];
      };
    };
}
