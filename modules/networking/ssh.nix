# SSH across all classes: shared known hosts (nixos + darwin), the OpenSSH
# server hardening per platform, and the user's client config and forwarded agent (home-manager).
let
  # update: ssh-keyscan -t ed25519 URL_OR_IP
  knownHosts = {
    "github.com".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
    "gitlab.com".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAfuCHKVTjquxvt6CM6tdG4SLp1Btn/nOeHHE5UOzRdf";
    "gitlab.rlp.net".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMqZhJQejjLLmvCk0wEgSDN5+6oCgp3ggKw0MBl5VDXI";
    "eu.nixbuild.net".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPIQCZc54poJ8vqawd8TraNryQeJnvH1eLpIDgbiqymM";
    "gpu.wi2.uni-trier.de".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFjEIHTnzAhYtFJhcXrWm7OuzWli/YUNMsq9xmlEjUfE";
    "macpro.taildc4a8b.ts.net".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIP5n2KpAU3E8iHy56vNURjh7E3l0EjkZ6BX450Z44hiH";
    "raspi.taildc4a8b.ts.net".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPdw8DbaVVr/Hu/bs0auABdStw9QaLpysIlbNNLXX9MV";
    "pythia.dfki.uni-trier.de".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJcTa4RyGRqs6BpVzkY0goeUIMUA3dVMHZAnrKvb78uL";
    "raise.dfki.de".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM1nnFyFYCUDMUQzia4jzpaFcSURq4Dn7Tkr4QUBd1ti";
  };
  sshdSettings = {
    # reap dead clients so their forwarded agent sockets vanish
    ClientAliveInterval = 30;
    KbdInteractiveAuthentication = false;
    PasswordAuthentication = false;
    PermitRootLogin = "no";
    X11Forwarding = false;
  };
in
{
  flake.modules.nixos.base =
    { config, lib, ... }:
    {
      programs.ssh = { inherit knownHosts; };
      security.pam = lib.mkIf config.services.openssh.enable {
        rssh.enable = true;
        services.sudo.rssh = true;
      };
      programs.mosh = {
        enable = false;
        openFirewall = true;
      };
      services.eternal-terminal.enable = false;
      services.openssh = {
        enable = lib.mkDefault true;
        authorizedKeysInHomedir = false;
        openFirewall = true;
        settings = sshdSettings;
        hostKeys = [
          {
            path = "/etc/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
        ];
      };
    };

  flake.modules.darwin.base =
    { lib, pkgs, ... }:
    {
      programs.ssh = { inherit knownHosts; };
      # nixos rssh counterpart tried before Touch ID,
      # the stock macOS sudoers already keeps SSH_AUTH_SOCK
      security.pam.services.sudo_local.text = lib.mkBefore ''
        auth       sufficient     ${pkgs.pam_rssh}/lib/libpam_rssh.dylib auth_key_file=/etc/ssh/nix_authorized_keys.d/$ruser
      '';
      programs.mosh.enable = false;
      services.eternal-terminal.enable = false;
      services.openssh = {
        enable = true;
        settings = sshdSettings;
      };
    };

  flake.modules.homeManager.default =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      # a live forwarded agent of an ssh login, stable across reconnects
      agentLink = "${config.home.homeDirectory}/.ssh/ssh_auth_sock";
    in
    {
      # Only a dead link is replaced, so the short commands that rex and herdr run over ssh
      # cannot take it from a live login and leave it dangling once they finish.
      home.file.".ssh/rc".text = ''
        if [ -S "$SSH_AUTH_SOCK" ] && ! ${lib.getExe config.custom.commands.ssh-agent-alive}; then
          ln -sf "$SSH_AUTH_SOCK" ${agentLink}
        fi
      '';
      # Interactive shells only, sshd runs the rc through `fish -c`,
      # where session variables would already hide the fresh socket.
      # This also replaces the socket Rex gives its terminals, which needs `rex forward ssh-agent`,
      # while the link follows the agent that the Rex app forwards over ssh:// by itself.
      programs.fish.interactiveShellInit = "set -gx SSH_AUTH_SOCK ${agentLink}";
      programs.bash.initExtra = "export SSH_AUTH_SOCK=${agentLink}";
      programs.zsh.initContent = "export SSH_AUTH_SOCK=${agentLink}";
      custom.commands =
        let
          ssh = lib.getExe pkgs.openssh;
        in
        {
          # The link dangles once its login ends or goes stale after a crash.
          # Exit code 2 of ssh-add means unreachable, the timeout guards against stalled connections.
          ssh-agent-alive = {
            runtimeInputs = [
              pkgs.coreutils
              pkgs.openssh
            ];
            text = /* bash */ ''
              # @describe Check whether the forwarded agent behind the stable link is reachable

              SSH_AUTH_SOCK=${agentLink} timeout 3 ssh-add -l >/dev/null 2>&1 || [[ $? -le 1 ]]
            '';
          };
          # Discarding the known hosts file makes ssh announce the host key as
          # newly added on every run, so drop anything below an error.
          ssh-once.text = /* bash */ ''
            # @describe Connect with ssh without checking or remembering the host key
            # @arg args~ Arguments of ssh

            exec ${ssh} -o "StrictHostKeyChecking=no" -o "UserKnownHostsFile=/dev/null" -o "LogLevel=ERROR" "$@"
          '';
          nixbuild-shell.text = /* bash */ ''
            # @describe Open the nixbuild.net shell

            exec ${lib.getExe pkgs.rlwrap} ${ssh} eu.nixbuild.net shell
          '';
        };
      programs.ssh = {
        enable = lib.mkDefault config.custom.features.graphical.enable;
        enableDefaultConfig = false;
        includes = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin [
          "${config.home.homeDirectory}/.orbstack/ssh/config"
        ];
        settings = {
          # Prefer a live forwarded agent in shells over the IdentityAgent of `*` (1Password),
          # GUI apps lack the link and stay with 1Password.
          forwardedAgent = {
            header = "Match exec 'test \"$SSH_AUTH_SOCK\" = ${agentLink} && ${lib.getExe config.custom.commands.ssh-agent-alive}'";
            IdentityAgent = agentLink;
          };
          "gpu" = {
            HostName = "gpu.wi2.uni-trier.de";
            ForwardAgent = true;
            User = "lenz";
          };
          "kitei" = {
            HostName = "kitei-gpu.wi2.uni-trier.de";
            User = "compute";
          };
          "raise" = {
            HostName = "raise.dfki.de";
            ForwardAgent = true;
            User = "mlenz";
          };
          "macpro homeserver" = {
            HostName = "macpro.taildc4a8b.ts.net";
            ForwardAgent = true;
            User = "mlenz";
          };
          "pythia" = {
            HostName = "pythia.dfki.uni-trier.de";
            ForwardAgent = true;
            User = "mlenz";
          };
          # The tunnel, which fails if the port is taken, lives as long as the llmhop monitor.
          "pythia-llm" = {
            HostName = "pythia.dfki.uni-trier.de";
            User = "mlenz";
            LocalForward = [
              {
                bind.port = 18080;
                host.address = "/run/llmhop/wheel.sock";
              }
            ];
            RemoteCommand = "llmhop top";
            RequestTTY = true;
            ExitOnForwardFailure = true;
          };
          "raspi" = {
            HostName = "raspi.taildc4a8b.ts.net";
            ForwardAgent = true;
            User = "mlenz";
          };
        };
      };
    };
}
