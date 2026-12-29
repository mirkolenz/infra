{
  configurations.darwin.mirkos-macbook.module =
    { config, lib, ... }:
    let
      hm = config.home-manager.users.${config.custom.user.login};
      home = hm.home.homeDirectory;
    in
    lib.mkMerge [
      # granted before the first backup runs
      { custom.fullDiskAccess.enable = true; }

      # disabled until the 1Password item exists
      (lib.mkIf false {
        custom.restic.enable = true;

        services.restic.backups = {
          local = {
            interval = [ { Minute = 0; } ];
            paths = map (name: "${home}/${name}") [
              "Databases"
              "Desktop"
              "Developer"
              "Documents"
              "Downloads"
              "Knowledge-Base"
              "Movies"
              "Music"
              "Pictures"
              "Private"
              "Public"
              "Windows"
              "Zotero"
            ];
            exclude = config.custom.backupIgnores;
            extraBackupArgs = [ "--exclude-cloud-files" ];
          };

          # Only the projects have to leave the house.
          offsite = {
            interval = [ { Minute = 30; } ];
            paths = [ hm.xdg.userDirs.projects ];
            exclude = config.custom.backupIgnores ++ [
              # must not leave the house, even if a listed directory contains them one day
              hm.custom.privateProjects
            ];
            extraBackupArgs = [ "--exclude-cloud-files" ];
          };
        };
      })
    ];
}
