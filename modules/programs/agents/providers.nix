{
  flake.modules.homeManager.default =
    {
      lib,
      config,
      ...
    }@args:
    let
      llamaCpp = args.osConfig.services.llama-cpp or { enable = false; };
      mlxServe = args.osConfig.services.mlx-serve or { enable = false; };
      splash = args.osConfig.services.splash or { enable = false; };
      pythiaTunnel = lib.head config.programs.ssh.settings.pythia-llm.data.LocalForward;
      # the models of all providers by the name they are served under
      catalog = {
        "qwen3.6-35b-a3b" = {
          label = "Qwen 3.6 MoE";
          output = 32768;
        };
        # https://unsloth.ai/docs/models/qwen3.8#thinking--preserve-thinking
        "qwen3.8-27b" = {
          label = "Qwen 3.8";
          output = 32768;
          # https://recipes.vllm.ai/Qwen/Qwen3.8-27B
          efforts = [
            "low"
            "medium"
            "xhigh"
          ];
          effort = "xhigh";
        };
      };
      model = name: context: catalog.${name} // { inherit context; };
    in
    {
      programs.agents.providers = {
        # the vLLM of pythia, reached through the `pythia-llm` ssh tunnel
        pythia = lib.mkIf config.programs.ssh.enable {
          label = "Pythia";
          url = "http://127.0.0.1:${toString pythiaTunnel.bind.port}";
          # the native context, which vLLM serves without `max-model-len`
          models."qwen3.8-27b" = model "qwen3.8-27b" 262144;
        };

        # the offline fallbacks, serving the models of the local servers

        llama-cpp = lib.mkIf llamaCpp.enable {
          label = "llama.cpp";
          url = "http://${llamaCpp.settings.host}:${toString llamaCpp.settings.port}";
          models = lib.mapAttrs (name: _: model name llamaCpp.presets."*".ctx-size) (
            lib.removeAttrs llamaCpp.presets [ "*" ]
          );
        };

        mlx-serve = lib.mkIf mlxServe.enable {
          label = "mlx-serve";
          url = "http://${mlxServe.settings.host}:${toString mlxServe.settings.port}";
          models = lib.mapAttrs (name: entry: model name entry.settings.ctx_size) mlxServe.models;
        };
      }
      // lib.mapAttrs' (
        name: instance:
        lib.nameValuePair "splash-${name}" (
          lib.mkIf splash.enable {
            label = "Splash ${name}";
            url = "http://${splash.settings.host}:${toString instance.port}";
            models.${instance.served-model-name} = model instance.served-model-name instance.max-context;
          }
        )
      ) (splash.instances or { });
    };
}
