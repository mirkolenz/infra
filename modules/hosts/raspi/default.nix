{ config, ... }:
let
  inherit (config.flake.modules) nixos;
in
{
  configurations.nixos.raspi = {
    system = "aarch64-linux";
    module = {
      imports = [
        nixos.default
        nixos.low-end
        nixos.tailscale-exit-node
      ];

      custom.user.login = "mlenz";
      users.users.mlenz.uid = 1000;
      users.groups.mlenz.gid = 1000;

      custom.features.unattended.enable = true;
    };
  };
}
