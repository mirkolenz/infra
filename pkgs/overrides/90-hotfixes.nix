final: prev:
let
  # CI skips the overrides whose builds exceed the time or memory of its runners,
  # so the hosts build them until they can go.
  inherit (prev.lib) dontDistribute;

  # mago pins its own toolchain, so take the rustc it was built with instead of the default one.
  magoRustc =
    (prev.lib.findSingle (input: prev.lib.getName input == "rustc")
      (throw "mago has no rustc among its build inputs")
      (throw "mago has several rustc among its build inputs")
      prev.mago.nativeBuildInputs
    ).unwrapped;

  # Clang 23 breaks these packages, so build them with the previous default of nixpkgs.
  withClang21 = package: argument: package.override { ${argument} = final.llvmPackages_21.stdenv; };
in
{
  # mago links with an rpath into the rustlib of rustc, which pulls its gigabyte into every
  # closure with mago, such as those of the formatters. No upstream report yet.
  # `runCommand` over `runCommandLocal`, since substituting the result spares fetching rustc.
  mago =
    final.runCommand prev.mago.name
      {
        inherit (prev.mago) pname version meta;
        nativeBuildInputs = [ final.removeReferencesTo ];
        disallowedReferences = [ magoRustc ];
      }
      ''
        cp -R ${prev.mago} $out
        chmod -R u+w $out
        remove-references-to -t ${magoRustc} $out/bin/mago
      '';

  # nixpkgs pins nilaway from 2025-03, whose vendored golang.org/x/tools panics
  # with `unexpected expr: *ast.KeyValueExpr` while building the SSA of Go 1.27 code on linux.
  # The integration tests of the root package exceed the time and memory of the CI runners.
  # https://github.com/NixOS/nixpkgs/pull/602321
  nilaway = prev.nilaway.overrideAttrs {
    doCheck = false;
    version = "0-unstable-2026-09-18";
    src = final.fetchFromGitHub {
      owner = "uber-go";
      repo = "nilaway";
      rev = "acb8859b9031bb9496be97e027df5573f9fb5340";
      hash = "sha256-GvDZ5tlvOrTI93tYcIcLd45ZHdqwFopVtoBffD/kbuM=";
    };
    vendorHash = "sha256-qVmvDneq6V/q5UHZ/Cjjqd5/XPPNfvVGoxwg9nz4/Ds=";
  };

  # The docs of Python 3.14.11 open their search scorer relative to `Doc`, where upstream runs
  # sphinx, while nixpkgs runs it from the source root.
  # Only the `doc` attribute is replaced, so Python itself is not rebuilt.
  # https://github.com/NixOS/nixpkgs/pull/607264
  python3 = prev.python3 // {
    doc = prev.python3.doc.overrideAttrs {
      preBuildSphinx = "cd Doc";
      sphinxRoot = ".";
    };
  };

  # Its distribution is named `cyclonedx-bom`, which the metadata check rejects.
  # https://github.com/NixOS/nixpkgs/pull/586294
  cyclonedx-python = prev.cyclonedx-python.overridePythonAttrs { dontCheckPythonMetadata = true; };

  # devenv builds Nix 2.35 from the components of the git version, which moved to libgit2 2.
  # https://github.com/NixOS/nixpkgs/pull/606791
  # On darwin, CI cannot build the `zig_0_15` it needs.
  devenv = prev.lib.addMetaAttrs { hydraPlatforms = prev.lib.platforms.linux; } (
    prev.devenv.override {
      nixVersions = prev.nixVersions // {
        nixComponents_git = prev.nixVersions.nixComponents_git.overrideScope (
          _: _: { inherit (final) libgit2; }
        );
      };
    }
  );

  # Caps tomli at 2.4 while nixpkgs is already on 2.5. No upstream report yet.
  semgrep = prev.semgrep.overridePythonAttrs (prevAttrs: {
    pythonRelaxDeps = prevAttrs.pythonRelaxDeps ++ [ "tomli" ];
  });

  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (
      _: pyprev:
      # These plugins carry the versions of the libraries they bundle rather than that of the release,
      # which the metadata check rejects since it covers setuptools packages as well.
      # https://github.com/NixOS/nixpkgs/pull/586294
      prev.lib.genAttrs [
        "extractcode-7z"
        "extractcode-libarchive"
        "typecode-libmagic"
      ] (name: pyprev.${name}.overridePythonAttrs { dontCheckPythonMetadata = true; })
      // prev.lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {
        # Its tests wait forever for a server that the sandbox keeps from binding its port,
        # and a few fail on aarch64-darwin even with local networking.
        # https://github.com/NixOS/nixpkgs/issues/607050
        fakeredis = pyprev.fakeredis.overridePythonAttrs { doCheck = false; };
      }
    )
  ];
}
// (prev.lib.optionalAttrs prev.stdenv.hostPlatform.isLinux {

  # Vicinae pins GCC 15 on linux, but numen uses GCC 16 and requires GLIBCXX_3.4.36.
  # No upstream report, drop it once the pin is gone.
  # https://github.com/vicinaehq/vicinae/blob/main/nix/vicinae.nix
  vicinae = prev.vicinae.override { gcc15Stdenv = final.stdenv; };

  # Needed by `facetimehd-calibration` through `unar`, version 1.32.0 supports clang 23.
  # https://github.com/NixOS/nixpkgs/issues/607173
  gnustep-base = withClang21 prev.gnustep-base "clangStdenv";

  # Passes `--targets` to npm, which npm 12 of Node.js 27 rejects as an unknown flag.
  # https://github.com/NixOS/nixpkgs/pull/607305
  iosevka = prev.iosevka.override { nodejs_latest = final.nodejs; };

  # Allow Sushi previews to fill up to 75% of the screen instead of half.
  sushi = prev.sushi.overrideAttrs (prevAttrs: {
    postPatch = (prevAttrs.postPatch or "") + ''
      substituteInPlace src/core/mainWindow.js \
        --replace-fail 'WINDOW_MAX_PERCENT_W = 0.5' 'WINDOW_MAX_PERCENT_W = 0.75' \
        --replace-fail 'WINDOW_MAX_PERCENT_H = 0.5' 'WINDOW_MAX_PERCENT_H = 0.75'
    '';
  });

  # The window of tuxpaint identifies itself as TuxPaint.TuxPaint, which its desktop entry does
  # not declare, so GNOME shows the running app apart from its launcher. No upstream report yet.
  tuxpaint = dontDistribute (
    prev.tuxpaint.overrideAttrs (prevAttrs: {
      nativeBuildInputs = (prevAttrs.nativeBuildInputs or [ ]) ++ [ final.desktop-file-utils ];
      postInstall = (prevAttrs.postInstall or "") + ''
        desktop-file-edit --set-key=StartupWMClass --set-value=TuxPaint.TuxPaint \
          $out/share/applications/tuxpaint.desktop
      '';
    })
  );

})
// (prev.lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {

  # Fails its test for floating-point exceptions. No upstream report yet.
  geos = withClang21 prev.geos "stdenv";

  # Needed by `podman` through `krunkit`.
  # https://github.com/NixOS/nixpkgs/issues/607201
  gfxstream = withClang21 prev.gfxstream "stdenv";

  # Only cached while `gfxstream` is unpatched. A local build fails its version check,
  # since the sandbox denies reading the `/etc/containers/containers.conf` of the host.
  podman = prev.podman.overrideAttrs { doInstallCheck = false; };

  # Version 23 needs `codesign` on darwin, which its sandbox lacks. Needed by `nixvim` through
  # `debugpy`. No upstream report yet.
  inherit (final.llvmPackages_22) lldb;

  # Needed by `termscp`, `flow-control`, and `devenv`. No upstream report yet.
  samba4 = withClang21 prev.samba4 "stdenv";
  # The zig builds declare up to 8 GB of memory, more than the CI runner has.
  zig_0_15 = dontDistribute (withClang21 prev.zig_0_15 "stdenv");
  zig_0_16 = dontDistribute (withClang21 prev.zig_0_16 "stdenv");

  # libvirt links with -flat_namespace for its test mocks, so once a process has loaded Apple's
  # libxml2 2.9 through system frameworks, its libxml2 calls bind there instead of to libxml2 2.15.
  # The void xmlSchemaInitTypes of 2.9 then returns garbage, failing XML validation at random.
  # Two-level binding fixes that, but breaks the test mocks, which need flat lookups.
  # Closed without a merge: https://github.com/NixOS/nixpkgs/pull/602011
  libvirt = prev.libvirt.overrideAttrs (prevAttrs: {
    postPatch = prevAttrs.postPatch + ''
      substituteInPlace meson.build --replace-fail "'-Wl,-flat_namespace'" "[]"
    '';
    doCheck = false;
  });

  # nixpkgs carries a separate vendorHash per platform for scorecard, and the darwin one went
  # stale: the go module proxy no longer reproduces it, so the fixed-output go-modules derivation
  # fails before the build starts. The linux hash still matches, which is why hydra only reports
  # darwin failures. Pin the hash the current dependency set produces until nixpkgs rewrites it.
  # The vendored modernc.org/libc also panics in the darwin sandbox when it reads /etc/protocols
  # and /etc/services, so the tests get the iana-etc copies through libredirect.
  # Its setup hook would also apply to `go build` and break it, so it is only injected for tests.
  scorecard = prev.scorecard.overrideAttrs (
    prevAttrs:
    {
      preCheck = prevAttrs.preCheck + ''
        export DYLD_INSERT_LIBRARIES=${final.libredirect}/lib/libredirect.dylib
        export NIX_REDIRECTS=/etc/protocols=${final.iana-etc}/etc/protocols:/etc/services=${final.iana-etc}/etc/services
      '';
    }
    // prev.lib.optionalAttrs (prevAttrs.version == "5.5.0") {
      vendorHash = "sha256-0KKKZheDNRPLBWtwXgXXG+ixpESO+Gq1FsW83PldiVo=";
    }
  );

})
