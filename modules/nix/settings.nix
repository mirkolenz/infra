# Nix settings merged straight into the canonical paths: nix.settings for nixos,
# the installer and standalone home-manager, determinateNix.customSettings for darwin.
# The daemon trusts no user but root, so flake configs and client options cannot
# reconfigure it (https://github.com/archie-judd/agent-sandbox.nix).
# https://nixos.org/manual/nix/unstable/command-ref/conf-file.html#available-settings
let
  # Settings safe to apply unprivileged, shared by home-manager, nixos and darwin.
  unprivilegedSettings = {
    # https://nix.dev/manual/nix/latest/development/experimental-features
    experimental-features = [
      "configurable-impure-env"
      "flakes"
      "nix-command"
      "pipe-operators"
    ];
    nix-path = [
      "nixpkgs=flake:nixpkgs"
    ];
    accept-flake-config = true;
    commit-lock-file-summary = "chore(deps/nix): update";
    fallback = true;
    keep-going = true;
    lint-url-literals = "fatal";
    use-xdg-base-directories = true;
    warn-dirty = false;
  };
  daemonSettings = unprivilegedSettings // {
    # Caches an untrusted client may enable through a flake's nixConfig.
    trusted-substituters = [
      "https://mirkolenz.cachix.org"
      "https://install.determinate.systems"
      "https://recap.cachix.org"
      "https://wi2trier.cachix.org"
      "https://dfki-ebls.cachix.org"
    ];
    extra-trusted-public-keys = [
      "mirkolenz.cachix.org-1:R0dgCJ93t33K/gncNbKgUdJzwgsYVXeExRsZNz5jpho="
      "cache.flakehub.com-3:hJuILl5sVK4iKm86JzgdXW12Y2Hwd5G07qKtHTOcDCM="
      "recap.cachix.org-1:KElwRDtaJbbQxmmS2SyxWHqs9bdJbaZHzb2iINTfQws="
      "wi2trier.cachix.org-1:8wJvKtRD8XUqYZMdjECTsN1zWxHy9kvp5aoPQiAm1fY="
      "dfki-ebls.cachix.org-1:hImWYLrtbzgibnK8e09XXT2EID923m6D08fHmASB/kE="
    ];
    # Hard-links at build time, the only mechanism that also works on darwin,
    # where determinate-nixd runs the daemon and nix.optimise is unavailable.
    auto-optimise-store = true;
    download-buffer-size = 64 * 1024 * 1024; # 64 MiB per transfer
    # Only trusted users can set log-lines, see https://github.com/NixOS/nix/issues/13399
    log-lines = 200;
  };
in
{
  flake.modules = {
    nixos.base.nix.settings = daemonSettings // {
      allowed-users = [ "@wheel" ];
      sandbox = true;
    };

    nixos.installer.nix.settings = daemonSettings;

    darwin.base.determinateNix.customSettings = daemonSettings // {
      allowed-users = [ "@admin" ];
      # `__noChroot` opts out the derivations of `pkgs/sandbox.nix`
      sandbox = "relaxed";
    };

    homeManager.standalone.nix.settings = unprivilegedSettings // {
      bash-prompt-prefix = "(nix:$name)\\040";
    };
  };
}
