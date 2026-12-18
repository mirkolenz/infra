{
  inputs,
  config,
  ...
}:
let
  inherit (config.flake.modules) nixos;
in
{
  configurations.nixos.wsl = {
    system = "x86_64-linux";
    module =
      { config, ... }:
      {
        imports = [
          nixos.default
          inputs.nixos-wsl.nixosModules.default
        ];

        custom.user.login = "mlenz";
        users.users.mlenz.uid = 1000;
        users.groups.mlenz.gid = 1000;

        # resolv.conf is managed by config.wsl.wslConf.network.generateResolvConf
        services.resolved.enable = false;

        # NixOS-WSL wraps the login shells through the perl users script, which userborn replaces.
        services.userborn.enable = false;

        # https://nix-community.github.io/NixOS-WSL/options.html
        wsl = {
          enable = true;
          defaultUser = config.custom.user.login;
        };
      };
  };
}
