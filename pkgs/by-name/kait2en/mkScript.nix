{
  lib,
  stdenvNoCC,
  kait2en,
}:
# Upstream bash helpers, installed rather than built, see `patchScript.nix`.
lib.extendMkDerivation {
  constructDrv = stdenvNoCC.mkDerivation;
  excludeDrvArgNames = [
    "script"
    "runtimeInputs"
    "units"
  ];
  extendDrvArgs =
    finalAttrs:
    {
      script,
      runtimeInputs ? [ ],
      # The sandbox overrides of its units, see `sandbox.nix`.
      units ? { },
      meta ? { },
      ...
    }:
    let
      program = "$out/bin/${finalAttrs.meta.mainProgram}";
    in
    {
      installPhase = ''
        runHook preInstall

        install -Dm555 ${script} ${program}
        ${kait2en.patchScript {
          path = program;
          inherit runtimeInputs;
        }}
        ${kait2en.installLicenses finalAttrs}

        runHook postInstall
      '';

      preFixup = kait2en.sandbox.install { inherit units; };

      strictDeps = true;
      __structuredAttrs = true;

      meta = kait2en.commonMeta // meta;
    };
}
