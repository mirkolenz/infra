{
  config,
  lib,
  lib',
  pkgs,
  ...
}:
let
  cfg = config.services.splash;
  inherit (lib) types;
  user = "splash";
in
{
  options = {
    services.splash = {
      enable = lib.mkEnableOption "Splash inference server";

      package = lib.mkPackageOption pkgs "splash-bin" { };

      settings = lib.mkOption {
        type = types.submodule {
          freeformType = types.attrsOf types.anything;
          options.host = lib.mkOption {
            type = types.str;
            default = "127.0.0.1";
            description = ''
              IP address on which the servers listen.
            '';
          };
        };
        default = { };
        example = {
          idle-release = "off";
          max-concurrent-requests = 2;
        };
        description = ''
          Command-line arguments of `splash serve` shared by all instances.

          See <https://github.com/incoai/splash/blob/main/docs/server.md#server-options> for the full list.
        '';
      };

      instances = lib.mkOption {
        type = types.attrsOf (
          types.submodule (
            { name, ... }:
            {
              freeformType = types.attrsOf types.anything;
              options = {
                model = lib.mkOption {
                  type = types.str;
                  example = "unsloth/Qwen3.8-27B-GGUF:UD-Q4_K_M";
                  description = ''
                    Hugging Face repository of the model, `OWNER/REPO` or `OWNER/REPO:VARIANT` for a GGUF.
                    Splash downloads it with its draft model on the first start.
                  '';
                };

                port = lib.mkOption {
                  type = types.port;
                  description = ''
                    Port on which the instance listens.
                  '';
                };

                served-model-name = lib.mkOption {
                  type = types.str;
                  default = name;
                  description = ''
                    Name under which the API serves the model, besides its repository.
                  '';
                };
              };
            }
          )
        );
        default = { };
        example."qwen3.8-27b" = {
          model = "unsloth/Qwen3.8-27B-GGUF:UD-Q4_K_M";
          port = 8000;
        };
        description = ''
          Servers by name, each serving one model through its own daemon.
          Further attributes are command-line arguments that take precedence over {option}`settings`.
        '';
      };

      home = lib.mkOption {
        type = types.str;
        default = "/private/var/lib/splash";
        description = ''
          The home directory of the service, holding the installed models.
        '';
      };

      cache = lib.mkOption {
        type = types.str;
        default = "/private/var/cache/splash";
        description = ''
          The Hugging Face directory holding the downloaded models (HF_HOME).
        '';
      };

      logDir = lib.mkOption {
        type = types.str;
        default = "/private/var/log/splash";
        description = ''
          The directory holding the log file of each instance.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    launchd.daemons = lib.mapAttrs' (
      name: instance:
      lib.nameValuePair "splash-${name}" {
        environment = {
          HOME = cfg.home;
          HF_HOME = cfg.cache;
          HF_HUB_DISABLE_TELEMETRY = "1";
        };
        command = lib.escapeShellArgs (
          [
            (lib.getExe cfg.package)
            "serve"
          ]
          ++ lib'.toCommandLine (cfg.settings // instance)
        );
        serviceConfig = config.custom.serviceUsers.${user}.serviceConfig // {
          StandardOutPath = "${cfg.logDir}/${name}.log";
          StandardErrorPath = "${cfg.logDir}/${name}.log";
        };
      }
    ) cfg.instances;

    custom.serviceUsers.${user} = {
      description = "Splash service";
      inherit (cfg) home;
      dirs = [
        cfg.cache
        cfg.logDir
      ];
    };
  };
}
