# Hidden users of system services, owning the paths their services write to.
{
  config,
  lib,
  lib',
  ...
}:
let
  inherit (lib) types;
  cfg = config.custom.serviceUsers;
  # fixed for every known user, so that its paths keep their owner while its service is disabled
  ids = {
    llamacpp = 551;
    mlxserve = 552;
    splash = 553;
    omlx = 554;
  };
  owned = user: [ user.home ] ++ user.dirs ++ lib.optional (user.log != null) user.log;
in
{
  options.custom.serviceUsers = lib.mkOption {
    type = types.attrsOf (
      types.submodule (
        { name, config, ... }:
        {
          options = {
            description = lib.mkOption {
              type = types.str;
              description = "Description of the user and its group.";
            };

            home = lib.mkOption {
              type = types.str;
              description = "Home directory of the user.";
            };

            dirs = lib.mkOption {
              type = types.listOf types.str;
              default = [ ];
              description = "Further directories owned by the user.";
            };

            log = lib.mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Log file owned by the user, which its daemons write their output to.";
            };

            serviceConfig = lib.mkOption {
              type = types.attrsOf types.anything;
              readOnly = true;
              description = "`serviceConfig` of a launchd server that runs as the user in its home.";
            };
          };

          config.serviceConfig =
            lib'.launchd.server
            // {
              UserName = name;
              GroupName = name;
              WorkingDirectory = config.home;
            }
            // lib.optionalAttrs (config.log != null) {
              StandardOutPath = config.log;
              StandardErrorPath = config.log;
            };
        }
      )
    );
    default = { };
    description = "Service users by name, each needs an id in this module.";
  };

  config = {
    ids.uids = ids;
    ids.gids = ids;

    users = {
      knownUsers = lib.attrNames ids;
      knownGroups = lib.attrNames ids;
      users = lib.mapAttrs (name: user: {
        uid = ids.${name};
        gid = ids.${name};
        shell = lib.mkDefault null;
        inherit (user) home description;
        isHidden = true;
      }) cfg;
      groups = lib.mapAttrs (name: user: {
        gid = ids.${name};
        inherit (user) description;
      }) cfg;
    };

    # runs before the users exist, so the ids replace their names
    system.activationScripts.preActivation.text = lib.concatMapAttrsStringSep "\n" (name: user: ''
      mkdir -p ${lib.escapeShellArgs ([ user.home ] ++ user.dirs)}
      ${lib.optionalString (user.log != null) "touch ${lib.escapeShellArg user.log}"}
      chown ${toString ids.${name}}:${toString ids.${name}} ${lib.escapeShellArgs (owned user)}
    '') cfg;
  };
}
