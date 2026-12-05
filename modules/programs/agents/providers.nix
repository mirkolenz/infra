{
  flake.modules.homeManager.default =
    {
      lib,
      config,
      ...
    }@args:
    let
      llamaCpp = args.osConfig.services.llama-cpp or { enable = false; };
      omlx = args.osConfig.services.omlx or { enable = false; };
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
        # https://unsloth.ai/docs/models/qwen4#thinking
        "qwen4-35b-a3b" = {
          label = "Qwen 4 MoE";
          output = 32768;
          # besides `off`, which turns thinking off, and `high` by default
          efforts = [
            "low"
            "high"
            "xhigh"
          ];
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

        omlx = lib.mkIf omlx.enable {
          label = "oMLX";
          url = "http://${omlx.settings.server.host}:${toString omlx.settings.server.port}";
          models = lib.mapAttrs (name: entry: model name entry.settings.max_context_window) omlx.models;
        };
      };
    };
}
