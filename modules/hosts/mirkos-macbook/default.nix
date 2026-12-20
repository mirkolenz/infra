{ config, lib, ... }:
let
  inherit (config.flake.modules) darwin;
in
{
  configurations.darwin.mirkos-macbook = {
    system = "aarch64-darwin";
    module = {
      imports = [ darwin.default ];

      custom.user.login = "mlenz";
      users.users.mlenz = {
        uid = 501;
        gid = 20;
      };

      networking.computerName = "Mirkos MacBook";
      custom.linuxBuilder = "orbstack";
      custom.features = {
        graphical.enable = lib.mkDefault true;
        extras.enable = lib.mkDefault true;
      };
    };
  };
}
