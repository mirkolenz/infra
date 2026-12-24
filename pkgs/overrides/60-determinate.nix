final: prev:
let
  inherit (prev) lib;
  inherit (final) rewrapPython;
  nix = final.inputs.determinate.inputs.nix.packages.${prev.stdenv.hostPlatform.system}.default;

  determinate = {
    nix = final.determinate-nix;
  };
  rewrapWithDeterminate = args: rewrapPython (args // { runtimeOverrides = determinate; });
  upstreamJobs = { inherit (prev) nix-eval-jobs; };
in
{
  # the one package taken from a flake's own package set, to keep Determinate's binary cache.
  # CI skips it, since Determinate's cache lacks its debug output, which a build would recreate.
  # meta is merged by hand, since `lib.dontDistribute` would drop the `out` below.
  determinate-nix = nix // {
    out = removeAttrs nix.out [
      "doc"
      "man"
    ];
    meta = nix.meta // {
      hydraPlatforms = [ ];
    };
  };

  disko = prev.disko.override determinate;

  nixos-rebuild = rewrapWithDeterminate { package = prev.nixos-rebuild; };
  nixpkgs-review = rewrapWithDeterminate {
    package = prev.nixpkgs-review;
    upstreamOverrides = upstreamJobs;
  };
  nix-update = rewrapWithDeterminate {
    package = prev.nix-update;
    upstreamOverrides.nixpkgs-review = prev.nixpkgs-review.override upstreamJobs;
  };
  # nix-fast-build gets Nix from nix-eval-jobs and otherwise resolves cachix via the registry.
  nix-fast-build = rewrapPython {
    package = prev.nix-fast-build;
    upstreamOverrides = upstreamJobs;
    extraPackages = [ final.cachix ];
  };

  # Only the wrapper needs a different Nix. Reuse the compiled Rust binary.
  nurl =
    final.runCommand prev.nurl.name
      {
        inherit (prev.nurl) meta pname version;
        nativeBuildInputs = [ final.makeBinaryWrapper ];
      }
      ''
        makeBinaryWrapper ${prev.nurl}/bin/.nurl-wrapped "$out/bin/nurl" \
          --prefix PATH : ${
            lib.makeBinPath [
              final.gitMinimal
              final.mercurial
              final.determinate-nix
            ]
          }
        ln -s ${prev.nurl}/share "$out/share"
      '';

  # nix-eval-jobs stays on upstream Nix with its warnings filtered.
  # Determinate's fork is not cached and warns as well, about the settings only its CLI knows.
  # nix-fast-build runs `nix-eval-jobs.nix`.
  nix-eval-jobs = final.writeShellApplication {
    name = "nix-eval-jobs";
    runtimeInputs = [
      final.gnugrep
      prev.nix-eval-jobs
    ];
    text = ''
      exec 2> >(grep -avxE --line-buffered "warning: unknown (setting|experimental feature) '[^']*'" >&2)
      exec nix-eval-jobs "$@"
    '';
    passthru.nix = final.determinate-nix;
  };

  # embeds nix and nurl at compile time, so any override forces a long rebuild.
  # keep it on upstream nurl to hit the binary cache.
  nix-init = prev.nix-init.override { inherit (prev) nurl; };
}
