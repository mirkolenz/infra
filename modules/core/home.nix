# Wires the homeManager buckets with a clear split:
#   base       - user-agnostic foundation (inputs, options, the `lib'` module
#                argument, host feature inheritance, home scaffolding). Injected
#                into every home via home-manager.sharedModules, so any future
#                user gets it for free. Home scaffolding lives in home-common.nix.
#   default    - the mlenz home: the cross-platform program set (feature files)
#                and the mlenz identity values.
#   linux      - default + the Linux desktop managers.
#   darwin     - default + macOS specialisation.
#   standalone - base + the foreign-distro tweaks, combined with a linux/darwin
#                bucket by the home builder; behaviour lives in home-standalone.nix.
#                Its package set is forced in by the builder, so nothing here
#                may set `nixpkgs.config` or `nixpkgs.overlays`.
# base accesses osConfig via the @-pattern so home-manager does not intercept it
# and force a recursive lookup when it is absent (standalone).
{
  inputs,
  config,
  lib',
  ...
}:
let
  inherit (config.flake) modules;
in
{
  flake.modules.homeManager.base =
    { lib, ... }@args:
    let
      osConfig = args.osConfig or { };
      standalone = !(args ? osConfig);
    in
    {
      imports = [
        inputs.nix-index-database.homeModules.nix-index
        inputs.opnix.homeManagerModules.default
        inputs.vicinae.homeManagerModules.default
        inputs.rex.homeManagerModules.default
        (inputs.import-tree ../../options/home-manager)
        (inputs.import-tree ../../options/shared)
      ];
      config = {
        _module.args = { inherit lib'; };
        custom = {
          inherit standalone;
          user.login = lib.mkIf (!standalone) osConfig.custom.user.login;
          features = osConfig.custom.features or { };
        };
      };
    };

  flake.modules.homeManager.linux.imports = [
    modules.homeManager.default
    inputs.cosmic-manager.homeManagerModules.default
    inputs.plasma-manager.homeModules.plasma-manager
  ];

  flake.modules.homeManager.darwin.imports = [
    modules.homeManager.default
  ];

  flake.modules.homeManager.standalone.imports = [ modules.homeManager.base ];
}
