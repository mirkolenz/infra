{
  configurations.darwin.mirkos-macbook.module =
    { config, ... }:
    let
      hm = config.home-manager.users.${config.custom.user.login};
      home = hm.home.homeDirectory;
    in
    {
      custom.restic = {
        local = {
          enable = true;
          settings = {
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
          };
        };

        # Only the projects have to leave the house.
        offsite = {
          enable = false;
          settings = {
            paths = [ hm.xdg.userDirs.projects ];
            exclude = config.custom.backupIgnores ++ [
              # must not leave the house, even if a listed directory contains them one day
              hm.custom.privateProjects
            ];
          };
        };
      };
    };
}
