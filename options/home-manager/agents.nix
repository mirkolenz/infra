{
  config,
  lib,
  lib',
  ...
}:
let
  inherit (lib) mkOption types;

  cfg = config.programs.agents;

  absolutePath = types.pathWith { absolute = true; };

  # an executable name, optionally followed by arguments
  command = types.strMatching "[A-Za-z0-9._+-]+( [^ ]+)*";

  listOption =
    elemType: description:
    mkOption {
      type = types.listOf elemType;
      default = [ ];
      inherit description;
    };

  effort = types.enum lib'.reasoningEfforts;

  nameOption =
    name:
    mkOption {
      type = types.str;
      default = name;
      defaultText = lib.literalMD "the attribute name";
      description = "Id by which the harnesses refer to it.";
    };

  labelOption =
    name:
    mkOption {
      type = types.str;
      default = name;
      defaultText = lib.literalExpression "name";
      description = "Name shown by the harnesses.";
    };
in
{
  meta.maintainers = with lib.maintainers; [ mirkolenz ];

  # Shared agent configuration, read by the module of every agent that can express
  # it. Nothing here writes a file on its own, so an agent whose home-manager module
  # lacks the matching option stays unconfigured until it gains one.
  options.programs.agents = {
    enable = lib.mkEnableOption "the agents, run within nono with the shared sandbox";

    context = mkOption {
      type = with types; either lines path;
      default = "";
      example = lib.literalExpression "./AGENTS.md";
      description = "Shared instructions, either inline or as a markdown file, handed to every agent as its global context.";
    };

    skills = mkOption {
      type = with types; either (attrsOf (either lines path)) path;
      default = { };
      example = lib.literalExpression "./skills";
      description = ''
        Agent Skills (https://agentskills.io/specification), handed to every agent,
        either a directory holding one directory per skill or an attribute set keyed by
        skill name. An attribute is a directory of its own, a single `SKILL.md`, or that
        file's content inline.
      '';
    };

    providers = mkOption {
      type = types.attrsOf (
        types.submodule (
          { name, config, ... }:
          {
            options = {
              name = nameOption name;
              label = labelOption config.name;
              url = mkOption {
                type = types.str;
                example = "http://127.0.0.1:8080";
                description = "Root URL of the server, which serves an OpenAI-compatible API below `/v1` without an API key.";
              };
              models = mkOption {
                type = types.attrsOf (
                  types.submodule (
                    { name, config, ... }:
                    {
                      options = {
                        name = nameOption name;
                        label = labelOption config.name;
                        context = mkOption {
                          type = types.ints.positive;
                          description = "Context window in tokens.";
                        };
                        output = mkOption {
                          type = types.ints.positive;
                          default = config.context;
                          defaultText = lib.literalExpression "config.context";
                          description = "Maximum output tokens.";
                        };
                        efforts = listOption effort ''
                          Levels of reasoning effort that the chat template takes as `reasoning_effort`,
                          empty for a model that only switches thinking on or off.
                        '';
                        effort = mkOption {
                          type = types.nullOr effort;
                          default = null;
                          description = "Reasoning effort sent by default, the one of the server when null.";
                        };
                      };
                    }
                  )
                );
                default = { };
                description = "Models by id.";
              };
            };
          }
        )
      );
      default = { };
      description = ''
        Self-hosted servers outside the catalogs of the harnesses, the facts about them that every harness shares.
        Which model a harness uses for what stays with the harness.
      '';
    };

    sandbox = {
      # Honoured by nono and every agent that sandboxes its network.
      # A leading `*.` matches subdomains only, a bare `*` every host.
      domains = {
        allow = listOption types.str "Hosts agents may reach.";
        deny = listOption types.str ''
          Hosts agents may not reach, winning over every allowed one,
          refused even when an agent would otherwise ask for them.
        '';
      };

      localhost = lib.mkEnableOption ''
        connecting to and listening on localhost, for local models and dev servers.
        Otherwise nono on Linux gives the agents a network namespace that only leaves through its proxy
      '';

      # Absolute paths, covering everything below.
      paths = {
        read = listOption absolutePath ''
          Paths agents may read, read-only even within a writable path, which only nono enforces.
        '';
        write = listOption absolutePath "Paths agents may read and write.";
        deny = listOption absolutePath ''
          Paths hidden from agents. nono on Linux refuses to start with one within a granted path.
        '';
      };

      projects = {
        enable = lib.mkEnableOption ''
          read and write access to the projects of `dirs` from every session, with the workspace paths
          of every repository within enforced, on Linux down to four levels.
          Projects elsewhere, such as confidential ones, stay out of reach unless an agent starts in them
          or is granted them explicitly
        '';
        dirs = mkOption {
          type = types.listOf absolutePath;
          default = [ config.xdg.userDirs.projects ];
          defaultText = lib.literalExpression "[ config.xdg.userDirs.projects ]";
          description = "Directories of public or non-critical projects.";
        };
      };

      # Paths relative to the workspaces, where `*` matches within a path segment and `**/` any directories.
      # Only nono enforces them, on macOS at any depth outside of temporary directories and caches,
      # on Linux at the workspace roots, the repositories within `projects.dirs`, and their git directories.
      workspace = {
        read = listOption types.str "Workspace paths agents may only read.";
        write = listOption types.str "Workspace paths exempt from a broader `read` or `deny` one.";
        deny = listOption types.str "Workspace paths hidden from agents.";
      };

      unixSockets = listOption types.str ''
        Unix sockets reachable from a sandbox, as the path it sees after symlink resolution.
        Everything else stays out of a subprocess' reach, under nono on Linux abstract sockets too.
      '';

      environment = {
        set = mkOption {
          type = with types; attrsOf str;
          default = { };
          example.ASTRO_TELEMETRY_DISABLED = "1";
          description = "Variables set for the agents and their subprocesses.";
        };
        unset = listOption types.str "Variables stripped from the agents and their subprocesses.";
        files = mkOption {
          type = types.attrsOf types.externalPath;
          default = { };
          example.GITHUB_TOKEN = "/var/lib/opnix/github-token";
          description = ''
            Variables loaded from files by nono before the sandbox starts.
            Missing, empty, unreadable, and non-regular files are skipped.
            The files may remain hidden from the agents.
          '';
        };
        templates = mkOption {
          type = with types; attrsOf str;
          default = { };
          example.NIX_CONFIG = "access-tokens = github.com=$GITHUB_TOKEN";
          description = ''
            Variables set within nono from `$`-templates over the variables it gives the agents,
            such as those of `files`. Skipped while a referenced variable is unset.
          '';
        };
      };

      # Matched as a prefix of a plain command line of the shell tool of an agent,
      # not within scripts, aliases or `sh -c`.
      commands = {
        allow = listOption command "Commands that agents run without asking.";
        deny = listOption command "Commands that agents refuse to run.";
      };
    };

    harnesses = mkOption {
      type = types.attrsOf (
        types.submodule (
          { name, ... }:
          {
            options = {
              herdrAgent = mkOption {
                type = types.str;
                default = name;
                defaultText = lib.literalMD "the attribute name";
                description = "Agent label by which herdr identifies the harness, unknown ones are ignored.";
              };

              launchers = mkOption {
                type = with types; attrsOf package;
                description = "Executables of the harness by name, each shadowed by a wrapper.";
              };

              aliases = mkOption {
                type = with types; attrsOf str;
                default = { };
                example.opus = "claude-opus-5-6";
                description = ''
                  Models by alias, each run through a shell alias per launcher passing `--model`,
                  named `<alias>-<installation>` for the launcher of an installation and `<alias>` otherwise.
                '';
              };

              sandboxArgs = mkOption {
                type = with types; listOf str;
                default = [ ];
                example = [ "--no-sandbox" ];
                description = "Arguments prepended to those of the harness, usually to disable its own sandbox.";
              };

              trailingSandboxArgs = mkOption {
                type = with types; listOf str;
                default = [ ];
                example = [ "--standalone" ];
                description = "Arguments appended to those of the harness, for flags its subcommands accept only after their name.";
              };

              addDirFlag = mkOption {
                type = with types; nullOr str;
                default = null;
                example = "--add-dir";
                description = ''
                  Flag of the harness that adds a workspace directory, passed for every `NONO_ALLOW` entry,
                  and whose own directories nono grants as well. Without one, the launcher takes `--add-dir`
                  itself and nono grants its directories alone.
                '';
              };

              # Granted like `programs.agents.sandbox.paths`, but within nono alone,
              # and only to the launchers of the installation they belong to.
              paths = mkOption {
                type = types.attrsOf (
                  types.submodule {
                    options = {
                      read = listOption absolutePath ''
                        Paths of the harness that it only reads within nono, such as the managed config
                        within its state directories, which it would run outside of nono later.
                      '';
                      write = listOption absolutePath "Paths of the harness that it writes, such as its state and login.";
                    };
                  }
                );
                default = { };
                example.default.write = [ "/home/user/.pi/agent" ];
                description = ''
                  Paths of the harness by installation, `default` for the regular one. Every launcher
                  of an installation gets the paths of that installation in all harnesses, so its agents
                  can run each other, but never those of another installation. The files home-manager
                  manages there stay readable to all of them, and so does the keychain on macOS,
                  which holds the login of every Claude installation.
                '';
              };

              domains = listOption types.str "Hosts the harness itself talks to, reachable within nono.";

              unixSocketDirs = mkOption {
                type = with types; listOf str;
                default = [ ];
                example = [ "/tmp/codex-browser-use" ];
                description = ''
                  Directories whose sockets the harness connects to within nono, such as those
                  of a desktop app it drives, skipped while missing.
                '';
              };
            };
          }
        )
      );
      default = { };
      description = ''
        Agent harnesses, whose launchers are shadowed by commands running them inside `nono run`
        with the profile of their installation, or the one `NONO_PROFILE` names,
        or directly inside nono.
        The directories of the comma-separated `NONO_ALLOW` and of `--add-dir` are granted by nono
        and passed to the harness through its `addDirFlag`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    programs.agents.sandbox.paths.write =
      lib.mkIf cfg.sandbox.projects.enable cfg.sandbox.projects.dirs;

    home.shellAliases = lib.concatMapAttrs (
      _name: harness:
      lib.concatMapAttrs (
        launcher: package:
        lib.mapAttrs' (
          alias: model:
          lib.nameValuePair "${alias}${lib.optionalString (package ? installation) "-${package.installation}"}" "${launcher} --model ${model}"
        ) harness.aliases
      ) harness.launchers
    ) cfg.harnesses;
  };
}
