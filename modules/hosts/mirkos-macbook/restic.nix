{
  configurations.darwin.mirkos-macbook.module =
    { config, lib, ... }:
    let
      inherit (config.custom.user) login;
      hm = config.home-manager.users.${login};
      home = hm.home.homeDirectory;
      op = config.services.onepassword-secrets;
      item = "Mirkos MacBook Restic";
    in
    lib.mkMerge [
      # granted before the first backup runs
      { custom.fullDiskAccess.enable = true; }

      # disabled until the 1Password item and the repositories exist
      (lib.mkIf false {
        services.restic.onepassword = { inherit item; };
        services.onepassword-secrets.secrets.resticLocalRepository.reference =
          "op://NixOS/${item}/local-repository";

        custom.backups = lib.mkMerge [
          (lib.genAttrs [ "local" "offsite" ] (_: {
            common.skipMeteredNetworks = true;
            backup = {
              initialize = true;
              inhibitsSleep = true;
              apfsSnapshot = true;
              exclude = config.custom.backupIgnores;
              extraBackupArgs = [
                "--exclude-caches"
                "--exclude-cloud-files"
                "--skip-if-unchanged"
              ];
            };
          }))
          {
            # The REST server of the homelab.
            # Replaces Time Machine, so it covers the whole home directory apart from the excludes.
            local = {
              common = {
                repositoryFile = op.secretPaths.resticLocalRepository;
                # shared with the offsite repository, which declares the secret
                passwordFile = op.secretPaths.resticPassword;
              };
              backup = {
                interval = [ { Minute = 0; } ];
                paths = [ home ];
                # virtual machines
                exclude = [ "${home}/Parallels" ];
              };
              prune.interval = [
                {
                  Hour = 12;
                  Minute = 30;
                }
              ];
            };

            # The S3 bucket at Wasabi.
            # Only lists what has to leave the house.
            offsite = {
              common.onepassword.enable = true;
              backup = {
                interval = [ { Minute = 30; } ];
                paths = [
                  hm.xdg.userDirs.projects
                  hm.xdg.userDirs.documents
                  "${home}/Knowledge-Base"
                  "${home}/Windows"
                ];
                # must not leave the house, even if a listed directory contains them one day
                exclude = [ hm.custom.privateProjects ];
              };
              prune.interval = [
                {
                  Hour = 13;
                  Minute = 0;
                }
              ];
            };
          }
        ];
      })
    ];
}
