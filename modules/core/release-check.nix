# nixpkgs tracks unstable while home-manager and nixvim track their main branches.
# Every nixvim `files` entry is a separate evaluation with its own check.
let
  noReleaseCheck.version.enableNixpkgsReleaseCheck = false;
in
{
  flake.modules.homeManager.base.home.enableNixpkgsReleaseCheck = false;

  flake.modules.nixvim.default =
    { lib, ... }:
    {
      imports = [ noReleaseCheck ];
      options.files = lib.mkOption {
        type = lib.types.attrsOf (lib.types.submoduleWith { modules = [ noReleaseCheck ]; });
      };
    };
}
