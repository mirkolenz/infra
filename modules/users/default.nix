# User accounts across nixos base/user and darwin.
let
  primaryUser = user: pkgs: {
    description = user.name;
    shell = pkgs.fish;
    openssh.authorizedKeys.keys = user.sshKeys;
  };

  subordinateRange = startField: [
    {
      ${startField} = 100000;
      count = 65536;
    }
  ];
in
{
  flake.modules.nixos.base =
    { pkgs, lib, ... }:
    {
      users = {
        mutableUsers = false;
        defaultUserShell = pkgs.fish;
      };

      # Would replace the perl script that creates users and groups on activation,
      # but nixos-install creates no users with it: https://github.com/NixOS/nixpkgs/issues/408507
      services.userborn.enable = lib.mkDefault false;
    };

  flake.modules.nixos.user =
    { config, pkgs, ... }:
    let
      inherit (config.custom) user;
    in
    {
      users.users.${user.login} = primaryUser user pkgs // {
        home = "/home/${user.login}";
        group = user.login;
        extraGroups = [ "wheel" ];
        isNormalUser = true;
        subUidRanges = subordinateRange "startUid";
        subGidRanges = subordinateRange "startGid";
      };
    };

  flake.modules.darwin.default =
    { config, pkgs, ... }:
    let
      inherit (config.custom) user;
    in
    {
      system.primaryUser = user.login;
      users = {
        knownUsers = [ user.login ];
        users.${user.login} = primaryUser user pkgs // {
          home = "/Users/${user.login}";
          isHidden = false;
        };
      };
    };
}
