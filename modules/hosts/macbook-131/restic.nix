{
  configurations.nixos.macbook-131.module =
    { config, lib, ... }:
    let
      hm = config.home-manager.users.${config.custom.user.login};
      home = hm.home.homeDirectory;
    in
    # disabled until the 1Password item and the repository exist
    lib.mkIf false {
      services.restic.onepassword.item = "MacBook 131 Restic";

      # Only lists what has to leave the house.
      custom.backups.offsite = {
        common.onepassword.enable = true;
        backup = {
          initialize = true;
          inhibitsSleep = true;
          timerConfig = {
            OnCalendar = "daily";
            Persistent = true;
          };
          paths = [
            hm.xdg.userDirs.projects
            hm.xdg.userDirs.documents
            hm.xdg.userDirs.desktop
            hm.xdg.userDirs.pictures
            "${home}/Knowledge-Base"
            "${home}/Zotero"
          ];
          exclude = config.custom.backupIgnores ++ [
            # must not leave the house, even if a listed directory contains them one day
            hm.custom.privateProjects
          ];
          extraBackupArgs = [
            "--exclude-caches"
            "--skip-if-unchanged"
          ];
        };
        prune.timerConfig = {
          OnCalendar = "12:30";
          Persistent = true;
        };
      };
    };
}
