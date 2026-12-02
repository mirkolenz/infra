{
  config,
  lib,
  lib',
  pkgs,
  ...
}:
let
  cfg = config.services.mlx-serve;
  inherit (lib) types;
  jsonFormat = pkgs.formats.json { };
  user = "mlxserve";
  stateDir = "${cfg.home}/.mlx-serve";
  modelDir = "${stateDir}/models";
  # keyed by the directory that `mlx-serve pull` downloads a repo to
  modelSettingsFile = jsonFormat.generate "mlx-serve-model-settings.json" (
    lib.mapAttrs' (
      alias: model: lib.nameValuePair "${modelDir}/${model.repo}" (model.settings // { inherit alias; })
    ) cfg.models
  );
in
{
  options = {
    services.mlx-serve = {
      enable = lib.mkEnableOption "mlx-serve inference server";

      package = lib.mkPackageOption pkgs "mlx-serve-bin" { };

      settings = lib.mkOption {
        type = types.submodule {
          freeformType = types.attrsOf types.anything;
          options = {
            host = lib.mkOption {
              type = types.str;
              default = "127.0.0.1";
              description = ''
                IP address on which the server listens, upstream defaults to all interfaces.
              '';
            };

            port = lib.mkOption {
              type = types.port;
              default = 11234;
              description = ''
                Port on which the server listens.
              '';
            };
          };
        };
        default = { };
        example = {
          max-resident-models = 1;
          prefix-cache-disk = "16GB";
        };
        description = ''
          Command-line arguments of `mlx-serve`.

          See <https://github.com/ddalcu/mlx-serve/blob/main/docs/cli.md#cli-options> for the full list.
        '';
      };

      models = lib.mkOption {
        type = types.attrsOf (
          types.submodule {
            options = {
              repo = lib.mkOption {
                type = types.str;
                example = "ddalcu/Qwen3.8-27B-MLX-Serve-4bit";
                description = ''
                  Hugging Face repository of the MLX or GGUF model, pulled before every start of the service.
                '';
              };

              settings = lib.mkOption {
                inherit (jsonFormat) type;
                default = { };
                example = {
                  ctx_size = 262144;
                  kv_quant = "8";
                };
                description = ''
                  Settings of the model, written to `model-settings.json` on every start of the service.

                  See <https://github.com/ddalcu/mlx-serve/blob/main/docs/reference.md#per-model-settings-mlx-servemodel-settingsjson-269> for the keys.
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
        default = "/private/var/lib/mlx-serve";
        description = ''
          The home directory of the service, holding the models and settings in `.mlx-serve`.
        '';
      };

      log = lib.mkOption {
        type = types.str;
        default = "/private/var/log/mlx-serve.log";
        description = ''
          The file that the service writes its output to.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    launchd.daemons.mlx-serve = {
      environment.HOME = cfg.home;
      # The server only reads the model settings, which the app would edit.
      # A failed pull, e.g. while offline, leaves the model to a later start.
      script = ''
        ln -sfn ${modelSettingsFile} ${stateDir}/model-settings.json
        for repo in ${lib.escapeShellArgs (lib.mapAttrsToList (_: model: model.repo) cfg.models)}; do
          ${lib.getExe cfg.package} pull "$repo" || echo "mlx-serve: failed to pull $repo" >&2 &
        done
        wait
        exec ${
          lib.escapeShellArgs (
            [
              (lib.getExe cfg.package)
              "--serve"
              "--model-dir"
              modelDir
            ]
            ++ lib'.toCommandLine cfg.settings
          )
        }
      '';
      inherit (config.custom.serviceUsers.${user}) serviceConfig;
    };

    custom.serviceUsers.${user} = {
      description = "mlx-serve service";
      inherit (cfg) home log;
      dirs = [ stateDir ];
    };
  };
}
