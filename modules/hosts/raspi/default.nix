{ config, ... }:
let
  inherit (config.flake) modules;
in
{
  configurations.nixos.raspi = {
    system = "aarch64-linux";
    module = {
      imports = [
        modules.nixos.default
        modules.nixos.low-end
      ];

      custom.user.login = "mlenz";
      users.users.mlenz.uid = 1000;
      users.groups.mlenz.gid = 1000;

      custom.features.unattended.enable = true;

      services.tailscale = {
        extraSetFlags = [
          "--advertise-exit-node"
        ];
        useRoutingFeatures = "server";
      };
    };
  };
}