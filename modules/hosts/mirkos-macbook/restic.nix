{
  configurations.darwin.mirkos-macbook.module =
    { config, lib, ... }:
    let
      inherit (config.custom.user) login;
      hm = config.home-manager.users.${login};
      home = hm.home.homeDirectory;
    in
    # disabled until the 1Password items and the repository exist
    lib.mkIf false {
      services.restic.onepassword.item = "Mirkos MacBook Restic";

      services.restic.backups = {
        offsite = {
          onepassword.enable = true;
          interval = [ { Minute = 0; } ];
          skipMeteredNetworks = true;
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

        offsite-prune = {
          onepassword.enable = true;
          skipMeteredNetworks = true;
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
