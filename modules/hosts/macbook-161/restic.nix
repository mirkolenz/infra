{
  configurations.nixos.macbook-161.module =
    { config, ... }:
    let
      op = config.services.onepassword-secrets;
    in
    {
      services.restic.backups.offsite = {
        initialize = true;
        inhibitsSleep = true;
        paths = [ config.users.users.${config.custom.user.login}.home ];
        exclude = config.custom.backupIgnores;
        repositoryFile = op.secretPaths.resticRepository;
        passwordFile = op.secretPaths.resticPassword;
        environmentFile = op.templatePaths.resticEnv;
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

      services.onepassword-secrets.templates.resticEnv = {
        path = "resticEnv";
        services = [ "restic-backups-offsite" ];
        content = ''
          AWS_ACCESS_KEY_ID=${op.placeholder.resticAccessKeyId}
          AWS_SECRET_ACCESS_KEY=${op.placeholder.resticSecretAccessKey}
        '';
      };
    };
}
