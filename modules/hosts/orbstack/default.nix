{ config, ... }:
let
  inherit (config.flake.modules) nixos;
  module = {
    imports = [
      nixos.default
      nixos.orbstack
    ];
  };
in
{
  # NixOS-in-OrbStack container base (the guest integration lives in hardware.nix).
  flake.modules.nixos.orbstack =
    {
      modulesPath,
      config,
      lib,
      ...
    }:
    {
      # https://github.com/NixOS/nixpkgs/blob/master/nixos/modules/virtualisation/lxc-instance-common.nix
      imports = [
        "${modulesPath}/virtualisation/lxc-container.nix"
      ];

      custom.user.login = "mlenz";

      # lxc imports installer/cd-dvd/channel.nix
      system.installer.channel.enable = false;

      home-manager.users.${config.custom.user.login} = {
        programs.fish.functions.fish_greeting.body = lib.mkForce "";
      };

      nix.settings.trusted-users = [ config.custom.user.login ];
    };

  configurations.nixos = {
    orbstack = {
      inherit module;
      system = "aarch64-linux";
    };
    orbstack-intel = {
      inherit module;
      system = "x86_64-linux";
    };
  };
}
