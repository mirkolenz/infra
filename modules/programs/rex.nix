# Rex terminal multiplexer, reached from other machines over ssh:// so that nothing listens
# on the network and sshd decides who gets in. On Linux, rex starts a personal server on
# demand, which exits once idle and so picks up updates by itself. On macOS the Rex app runs it.
{ config, inputs, ... }:
let
  # Plain ssh is the only way in, so the remote features stay off for every Rex on the machine.
  # https://www.superlogical.com/rex/docs/server/device-policy
  devicePolicy = {
    allow_remote_access = false;
    websocket_origins = [ ];
  };
  # Every account on the hosts of this flake has the entry, so ssh may announce xterm-rex to them.
  flakeHosts = builtins.attrNames (config.configurations.nixos // config.configurations.darwin);
  # Only the entry, since a second rex on PATH would shadow the one of the server.
  terminfo =
    { pkgs, ... }:
    {
      environment.systemPackages = [
        (pkgs.runCommand "rex-terminfo" { } ''
          mkdir -p $out/share
          cp -r ${inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.rex}/share/terminfo $out/share
        '')
      ];
    };
in
{
  flake.modules.nixos.default = {
    imports = [
      inputs.rex.nixosModules.default
      terminfo
    ];
    programs.rex = { inherit devicePolicy; };
  };

  flake.modules.darwin.default =
    { lib, pkgs, ... }:
    let
      target = lib.escapeShellArg "/Library/Application Support/rex";
      policy = pkgs.writeText "device-policy.jsonc" (builtins.toJSON ({ version = 1; } // devicePolicy));
    in
    {
      imports = [ terminfo ];
      # Rex refuses a policy that is a symbolic link or writable by others than root,
      # so every activation copies it rather than linking it from the store.
      system.activationScripts.postActivation.text = ''
        install -Dm0644 ${policy} ${target}/device-policy.jsonc
      '';
    };

  flake.modules.homeManager.default =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      rex = lib.getExe config.programs.rex.package;
      toLua = lib.generators.toLua { };
      rexBinDir = ''[[ ! -v REX_BIN_DIR ]] || export PATH="$REX_BIN_DIR:$PATH"'';
      # logind removes /run/user at logout without lingering, which would orphan the server
      # and its sessions. Outside of it, the server outlives the login like tmux or herdr.
      runtimeDir = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        REX_RUNTIME_DIR = "${config.xdg.stateHome}/rex/run";
      };
      # The activation lacks the session variables, and must never start a server.
      activationRex = "env ${
        lib.concatMapAttrsStringSep " " lib.toShellVar (runtimeDir // { REX_AUTOSTART = 0; })
      } ${rex}";
      # The actions run on the machine whose server loads this file, the Mac for the Rex app.
      # https://www.superlogical.com/rex/docs/customize/actions
      init = pkgs.writeTextFile {
        name = "init.lua";
        checkPhase = ''HOME="$TMPDIR" REX_AUTOSTART=0 ${rex} config check "$target"'';
        text = /* lua */ ''
          local shell = "com.superlogical.terminal.shell"

          rex.action{
            name = "open_project",
            title = "Open Project…",
            run = function(ctx, args)
              local result, err = rex.exec({ ${toLua (lib.getExe config.custom.commands.list-projects)} })
              if result == nil then error(err, 0) end
              if not result.ok then error(result.stderr, 0) end

              local items = {}
              for line in result.stdout:gmatch("[^\n]+") do
                local path, label = line:match("^(.-)\t(.*)$")
                items[#items + 1] = { id = path, title = label, icon = "folder" }
              end

              local dir = rex.ui.pick{ title = "Open project", placeholder = "Filter projects", items = items }
              if dir == nil then return end

              local _, failure = rex.session.new_window{
                layout = rex.layout.block{ flavor = shell, options = { cwd = dir } },
              }
              if failure ~= nil then error(failure, 0) end
            end,
          }

          -- A floating pane, so the agent pane keeps its size while the draft is open.
          rex.action{
            name = "prompt_editor",
            title = "Draft Prompt for Focused Agent",
            run = function(ctx, args)
              local _, err = rex.session.new_layer{
                bounds = { 0.1, 0.15, 0.8, 0.7 },
                focus = true,
                layout = rex.layout.block{
                  flavor = shell,
                  options = {
                    -- Rex puts the rex matching its server first on PATH.
                    command = {
                      ${toLua (lib.getExe config.custom.commands.prompt-editor)},
                      "rex", "send", "--submit", "--block", ctx.block_id,
                    },
                    shell = "none",
                  },
                },
              }
              if err ~= nil then error(err, 0) end
            end,
          }

          rex.bind("shift+cmd+o", "open_project")
          rex.bind("shift+cmd+e", "prompt_editor")
        '';
      };
    in
    {
      programs.rex = {
        enable = true;
        # Replaced by the guard below, which lets the hosts of this flake through.
        sshGuard = false;
        config = init;
      };
      # Rex detects a guard by what ssh announces, and without one, the server gives its terminals
      # xterm-256color instead of xterm-rex. Hosts without the entry get xterm-256color,
      # matched as typed and after the substitution by HostName.
      programs.ssh.settings.rex-guard = {
        header = "Match host ${
          lib.concatMapStringsSep "," (host: "!${host},!${host}.*") flakeHosts
        },* exec \"/bin/sh -c '[ x$TERM = xxterm-rex ]'\"";
        SetEnv.TERM = "xterm-256color";
      };
      # Shell startups of NixOS and nix-darwin reset PATH, which would put another rex
      # ahead of the one matching the server, such as the CLI bundled with the Rex app.
      programs.fish.interactiveShellInit = lib.mkAfter "not set -q REX_BIN_DIR; or fish_add_path --path --prepend --move $REX_BIN_DIR";
      programs.bash.initExtra = lib.mkAfter rexBinDir;
      programs.zsh.initContent = lib.mkAfter rexBinDir;
      home.sessionVariables = runtimeDir;
      # Rex does not watch its config, and there is nothing to reload without a running server.
      xdg.configFile."rex/init.lua".onChange = ''
        if ${activationRex} server status >/dev/null 2>&1; then
          run --quiet ${activationRex} config reload || warnEcho "Reloading the Rex config failed."
        fi
      '';
    };
}
