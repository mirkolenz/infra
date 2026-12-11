{ lib', ... }:
{
  flake.modules.homeManager.default =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      agents = config.programs.agents;
      cfg = config.programs.pi-coding-agent;

      # The thinking levels of pi are the efforts, where `off` stands for `none`.
      toLevel = effort: if effort == "none" then "off" else effort;

      # https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/models-configuration.md
      mkModel =
        model:
        {
          id = model.name;
          name = model.label;
          contextWindow = model.context;
          maxTokens = model.output;
        }
        // lib.optionalAttrs (model.efforts != [ ]) {
          reasoning = true;
          # null hides a level, every one left out would get the default of pi
          thinkingLevelMap = lib.listToAttrs (
            map (
              effort: lib.nameValuePair (toLevel effort) (if lib.elem effort model.efforts then effort else null)
            ) lib'.reasoningEfforts
          );
          compat = {
            thinkingFormat = "chat-template";
            supportsReasoningEffort = false;
            chatTemplateKwargs.reasoning_effort."$var" = "thinking.effort";
          };
        };

      # the startup level of every provider model with a default effort
      providerThinkingLevels = lib.concatMapAttrs (
        _: provider:
        lib.concatMapAttrs (
          _: model:
          lib.optionalAttrs (model.effort != null) {
            "${provider.name}/${model.name}" = toLevel model.effort;
          }
        ) provider.models
      ) agents.providers;

      inherit (agents.providers) pythia;
      qwen = pythia.models."qwen3.8-27b";
      qwenModel = "${pythia.name}/${qwen.name}";
    in
    lib.mkIf agents.enable (
      lib.mkMerge [
        {
          programs.pi-coding-agent = {
            enable = true;
            package = pkgs.pi-agent-bin;
            inherit (agents) context;
            # https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/settings.md
            settings = {
              enableInstallTelemetry = false;
              # the ChatGPT login comes from `/login openai`
              defaultProvider = "openai";
              defaultModel = "gpt-6.2-sol";
              modelThinkingLevels = providerThinkingLevels // {
                "openai/gpt-6.2-sol" = "high";
              };
            };
            # Unlike its built-in llama.cpp provider, a plain one needs no login.
            models.providers = lib.mapAttrs' (
              _: provider:
              lib.nameValuePair provider.name {
                name = provider.label;
                baseUrl = "${provider.url}/v1";
                api = "openai-completions";
                # makes the models available, the servers take no key
                apiKey = "none";
                models = map mkModel (lib.attrValues provider.models);
              }
            ) agents.providers;
          };
          # the upstream module has no option for the skills or the version check
          home.file = lib'.mkAgentSkills ".pi/agent/skills" agents.skills;
          home.sessionVariables.PI_SKIP_VERSION_CHECK = "1";
          programs.agents = {
            # pi has no sandbox of its own and no flag for extra directories, nono grants them alone
            harnesses.pi = {
              launchers.pi = cfg.package;
              # the sessions and the provider logins
              paths.default.write = [ cfg.configDir ];
              paths.default.read = [
                "${cfg.configDir}/AGENTS.md"
                "${cfg.configDir}/models.json"
                "${cfg.configDir}/settings.json"
                "${cfg.configDir}/skills"
              ];
              domains = [
                # the model catalog
                "pi.dev"
                # the subscription providers that the claude and codex harnesses use as well
                "api.anthropic.com"
                "claude.ai"
                "platform.claude.com"
                "api.openai.com"
                "auth.openai.com"
                "chatgpt.com"
              ];
            };
            # The project settings and resources load only after the project is trusted.
            sandbox.workspace.read = [ ".pi" ];
          };
        }
        # a profile and a stateless worker for other agents, see the `pythia-task` skill
        (lib.mkIf (agents.providers ? pythia) {
          programs.agents = {
            harnesses.pi.aliases.pi-qwen = qwenModel;
            sandbox.commands.allow = [ "pythia-task" ];
          };
          # `pi` resolves to the launcher, which runs it within nono or directly when inside it already.
          # Without a session, the project files, or the skills, which include this command.
          custom.commands.pythia-task.text = /* bash */ ''
            # @describe Run a self-contained task statelessly with ${qwen.label} on ${pythia.label} through pi
            # @flag -r --read-only  Only grant the tools that read files
            # @option -t --thinking[${lib.concatStringsSep "|" qwen.efforts}]  Reasoning effort, ${qwen.effort} by default
            # @arg task!  Task with all the context it needs

            args=(--print --no-session --offline --no-approve --no-skills --model ${qwenModel})

            if [[ -n ''${argc_read_only-} ]]; then
              args+=(--tools "read,grep,find,ls")
            fi

            if [[ -n ''${argc_thinking-} ]]; then
              args+=(--thinking "$argc_thinking")
            fi

            exec pi "''${args[@]}" -- "$argc_task"
          '';
        })
      ]
    );
}
