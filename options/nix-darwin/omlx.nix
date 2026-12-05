{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.omlx;
  inherit (lib) types;
  jsonFormat = pkgs.formats.json { };
  user = "omlx";
  hf = lib.getExe pkgs.huggingface-cli;
  settingsFile = jsonFormat.generate "omlx-settings.json" cfg.settings;
  # keyed by the id that oMLX derives from the cache directory `models--OWNER--REPO`
  modelSettingsFile = jsonFormat.generate "omlx-model-settings.json" {
    # the format of the settings, older ones are migrated on load
    version = 3;
    models = lib.mapAttrs' (
      alias: model:
      lib.nameValuePair (lib.replaceStrings [ "/" ] [ "--" ] model.repo) (
        model.settings // { model_alias = alias; }
      )
    ) cfg.models;
  };
in
{
  options = {
    services.omlx = {
      enable = lib.mkEnableOption "oMLX inference server";

      package = lib.mkPackageOption pkgs "omlx-bin" { };

      settings = lib.mkOption {
        type = types.submodule {
          freeformType = jsonFormat.type;
          options.server = {
            host = lib.mkOption {
              type = types.str;
              default = "127.0.0.1";
              description = ''
                IP address on which the server listens.
              '';
            };

            port = lib.mkOption {
              type = types.port;
              default = 8000;
              description = ''
                Port on which the server listens.
              '';
            };
          };
        };
        default = { };
        example = {
          cache.ssd_cache_max_size = "32GB";
          memory.memory_guard_tier = "safe";
        };
        description = ''
          Settings of oMLX by section, written to `settings.json` on every start of the service.
          Changes made in the admin UI only last until the next start.

          See <https://github.com/jundot/omlx/blob/main/omlx/settings.py> for the sections and their keys.
        '';
      };

      models = lib.mkOption {
        type = types.attrsOf (
          types.submodule {
            options = {
              repo = lib.mkOption {
                type = types.str;
                example = "Jundot/Qwen3.6-35B-A3B-oQ4e-mtp";
                description = ''
                  Hugging Face repository of the model, pulled before every start of the service.
                '';
              };

              settings = lib.mkOption {
                inherit (jsonFormat) type;
                default = { };
                example = {
                  max_context_window = 262144;
                  mtp_enabled = true;
                };
                description = ''
                  Settings of the model, written to `model_settings.json` on every start of the service.

                  See <https://github.com/jundot/omlx/blob/main/omlx/model_settings.py> for the keys.
                '';
              };
            };
          }
        );
        default = { };
        description = ''
          Models served under the name of their attribute, each loaded on demand.
        '';
      };

      home = lib.mkOption {
        type = types.str;
        default = "/private/var/lib/omlx";
        description = ''
          The home directory of the service and base path of oMLX, holding its settings, logs and prompt cache.
        '';
      };

      cache = lib.mkOption {
        type = types.str;
        default = "/private/var/cache/omlx";
        description = ''
          The Hugging Face directory holding the downloaded models (HF_HOME).
        '';
      };

      log = lib.mkOption {
        type = types.str;
        default = "/private/var/log/omlx.log";
        description = ''
          The file that the service writes its output to.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    launchd.daemons.omlx = {
      environment = {
        HOME = cfg.home;
        HF_HOME = cfg.cache;
        HF_HUB_DISABLE_TELEMETRY = "1";
        # mirrors the environment that the app starts the server with
        MallocSpaceEfficient = "1";
        OMLX_BASE_PATH = cfg.home;
        # lets the admin UI restart the server, which launchd then starts again
        OMLX_SUPERVISED = "launchd";
      };
      # The server rewrites both files on changes, replacing the links.
      # A failed pull, e.g. while offline, leaves the model to a later start.
      # Pruning drops the revisions that the pulls superseded, never the current ones.
      script = ''
        ln -sfn ${settingsFile} ${cfg.home}/settings.json
        ln -sfn ${modelSettingsFile} ${cfg.home}/model_settings.json
        for repo in ${lib.escapeShellArgs (lib.mapAttrsToList (_: model: model.repo) cfg.models)}; do
          ${hf} download --quiet "$repo"
        done
        ${hf} cache prune --yes
        exec ${lib.getExe cfg.package} serve
      '';
      inherit (config.custom.serviceUsers.${user}) serviceConfig;
    };

    custom.serviceUsers.${user} = {
      description = "oMLX service";
      inherit (cfg) home log;
      dirs = [ cfg.cache ];
    };
  };
}
