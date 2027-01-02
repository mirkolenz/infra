{
  configurations.nixos.macbook-131.module =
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
            inhibitsSleep = true;
            paths = map (name: "${home}/${name}") [
              "Databases"
              "Desktop"
              "Documents"
              "Downloads"
              "Knowledge-Base"
              "Music"
              "Pictures"
              "Private"
              "Projects"
              "Public"
              "Videos"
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
            inhibitsSleep = true;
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
