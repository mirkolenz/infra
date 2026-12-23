# The base of the nixvim modules and its variants: `default` for every home, `extras`
# adding the heavy language tooling for homes with `custom.features.extras`
# (see modules/programs/neovim.nix). The other files in this directory merge into
# flake.modules.nixvim.{default,extras}.
{
  config,
  inputs,
  lib',
  ...
}:
let
  inherit (config.flake.modules) nixvim;
in
{
  configurations.nixvim = {
    default.module = nixvim.default;
    extras.module = {
      imports = [
        nixvim.default
        nixvim.extras
      ];
      custom.features.extras.enable = true;
    };
  };

  flake.modules.nixvim.default = {
    _module.args = { inherit lib'; };
    imports = [
      (inputs.import-tree ../../options/shared)
      (inputs.import-tree ../../options/nixvim)
    ];

    viAlias = true;
    vimAlias = true;
    # the man page renders every nixvim option, the largest single cost of the build
    enableMan = false;

    # every plugin is Lua and the language servers bundle their runtimes,
    # so none of the remote plugin providers is needed
    withNodeJs = false;
    withPerl = false;
    withPython3 = false;
    withRuby = false;
  };
}
