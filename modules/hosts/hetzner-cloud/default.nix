{ config, ... }:
let
  inherit (config.flake.modules) nixos;
in
{
  configurations.nixos.hetzner-cloud = {
    system = "x86_64-linux";
    module = {
      imports = [ nixos.default ];

      custom.user.login = "mlenz";
      users.users.mlenz.uid = 1000;
      users.groups.mlenz.gid = 1000;

      custom.features.unattended.enable = true;

      boot.loader.systemd-boot.enable = true;

      # grow the root partition and filesystem after rescaling the server
      boot.growPartition = true;
      fileSystems."/".autoResize = true;
    };
  };
}
