{
  flake.modules.homeManager.default =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      agents = config.programs.agents;
      inherit (agents) sandbox;
      cfg = config.programs.codex;

      # the models of the ChatGPT plans
      aliases = {
        sol = "gpt-6.2-sol";
        astra = "gpt-6.3-astra";
        terra = "gpt-6.1-terra";
        luna = "gpt-6-luna";
      };

      prefixRule = decision: cmd: ''
        prefix_rule(pattern = ${lib.toJSON (lib.splitString " " cmd)}, decision = "${decision}")
      '';
    in
    lib.mkIf agents.enable {
      programs.codex = {
        enable = true;
        package = pkgs.codex-bin;
        inherit (agents) context skills;
        installations = {
          personal = { };
          work = { };
        };
        # https://developers.openai.com/codex/rules
        rules.commands = lib.concatStrings (
          map (prefixRule "allow") sandbox.commands.allow
          ++ map (prefixRule "forbidden") sandbox.commands.deny
        );
        # https://developers.openai.com/codex/config-reference
        # https://developers.openai.com/codex/config-schema.json
        settings = {
          model = aliases.astra;
          model_reasoning_effort = "high";
          model_verbosity = "low";
          agents = {
            default_subagent_model = aliases.sol;
            default_subagent_reasoning_effort = "high";
          };
          # counterpart to Claude's `allowUnsandboxedCommands = false`
          approval_policy.granular = {
            sandbox_approval = false;
            mcp_elicitations = true;
            rules = true;
            request_permissions = true;
            skill_approval = true;
          };
          approvals_reviewer = "auto_review";
          file_opener = "none";
          check_for_update_on_startup = false;
          web_search = "live";
          service_tier = "default";
          forced_login_method = "chatgpt";
          # https://developers.openai.com/codex/permissions
          default_permissions = "workspace-net";
          permissions.workspace-net = {
            # :workspace grants writable workspace roots, read-only .git/.codex within
            # them, :minimal read access, and write to :tmpdir and :slash_tmp (/tmp).
            extends = ":workspace";
            filesystem = {
              ":workspace_roots" = {
                ".git" = "write";
              };
            }
            // lib.genAttrs sandbox.paths.read (_: "read")
            // lib.genAttrs sandbox.paths.write (_: "write")
            # deny wins over the read granted by :workspace, keeping ssh keys unreadable
            // lib.genAttrs sandbox.paths.deny (_: "deny");
            network = {
              enabled = true;
              # also the connections to localhost and private networks
              allow_local_binding = sandbox.localhost;
              # Codex has no counterpart to claude's `strictAllowlist`: the one switch that
              # would let it ask for a host beyond this list is `sandbox_approval`, which
              # also reopens `require_escalated`, so the list stays the whole boundary.
              domains =
                lib.genAttrs sandbox.domains.allow (_: "allow") // lib.genAttrs sandbox.domains.deny (_: "deny");
              unix_sockets = lib.genAttrs sandbox.unixSockets (_: "allow");
            };
          };
          # the system skills codex ships, such as imagegen and skill-installer
          skills.bundled.enabled = false;
          features = {
            # the domain rules above need it to apply
            network_proxy = true;
            memories = false;
            # the ChatGPT connectors, as `disableClaudeAiConnectors` does for claude
            apps = false;
            browser_use = false;
            # such as sites, pages, or the office documents, since each adds its skills to every session
            plugins = false;
            # offers to install the MCP servers a skill asks for
            skill_mcp_dependency_install = false;
            # the switch to run a conversation on Codex Cloud
            tui_multi_backend = false;
          };
          tui = {
            vim_mode_default = true;
            # titled "Codex", which leaves the OSC 9 progress herdr reads untouched
            notification_method = "osc777";
            # scrolling within codex deadlocks its pty with nono
            alternate_screen = "never";
            copy_on_select = "always";
            show_tooltips = false;
            auto_recap = false;
          };
          notice = {
            hide_rate_limit_model_nudge = true;
          };
          shell_environment_policy = {
            filters = lib.genAttrs sandbox.environment.unset (_: "exclude");
            inherit (sandbox.environment) set;
          };
          desktop = {
            followUpQueueMode = "queue";
            show-context-window-usage = true;
            hotkey-window-projectless-default-enabled = true;
            appearanceDarkCodeThemeId = "codex";
            appearanceLightCodeThemeId = "codex";
            usePointerCursors = false;
            git-pull-request-merge-method = "squash";
            mac-menu-bar-enabled = false;
            open-in-target-preferences.global = "zed";
            composerPlainTextMode = true;
            enabled-reasoning-efforts = [
              "low"
              "medium"
              "high"
              "xhigh"
              "ultra"
              "max"
            ];
          };
        };
      };
      programs.agents = {
        # the login is kept in `auth.json`
        harnesses.codex = {
          inherit aliases;
          inherit (cfg) launchers;
          addDirFlag = "--add-dir";
          # nono takes over, and a running daemon would serve the session outside of it.
          # nono keeps config.toml read-only, so the profile receives trust and other writes,
          # layered on top and only loaded within nono.
          sandboxArgs = [
            "--no-daemon"
            "--profile"
            "nono"
            "-c"
            ''default_permissions=":danger-full-access"''
            # nono filters the domains, and on Linux denies the ephemeral ports this proxy binds
            "--disable"
            "network_proxy"
            # describes the sandbox of codex, which nono replaces
            "-c"
            "include_permissions_instructions=false"
          ];
          domains = [
            "auth.openai.com"
            "chatgpt.com"
          ];
          # the managed config, the hooks and the app-server daemon of every installation
          paths = cfg.sandboxPaths;
        };
        # The project config, except for the skills.
        # Codex protects `.agents` natively, except for the skills of every agent there.
        sandbox.workspace.read = [ ".codex" ];
        sandbox.workspace.write = [
          ".agents/skills"
          ".codex/skills"
        ];
      };
    };
}
