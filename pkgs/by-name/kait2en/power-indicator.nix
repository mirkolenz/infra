# GNOME Shell extension showing the system power measured by the T2 SMC.
# https://github.com/kaiT2en/KaiT2en-Fedora/tree/main/apps/t2-power-indicator
{
  buildNpmPackage,
  kait2en,
}:
let
  extensionUuid = "t2-power-indicator@kait2en";
in
buildNpmPackage (finalAttrs: {
  pname = "kait2en-power-indicator";
  version = "0.1.16-unstable-2026-11-29";

  src = kait2en.fetchSource {
    rev = "fd6338bd7c12eb5fdebe9b08bcaa035cca6f586d";
    hash = "sha256-FH4vWXOBF10YXEGs050FA4AwS/A0sF3YRtnfbef7md4=";
    root = "apps/t2-power-indicator";
  };

  sourceRoot = "${finalAttrs.src.name}/${finalAttrs.src.root}";
  npmDepsHash = "sha256-ICtZHaLs77CGjZQ1bwJywi4h6QgVkcmyJPWfR23kfVU=";

  installPhase = ''
    runHook preInstall

    install -Dm444 -t "$out/share/gnome-shell/extensions/${extensionUuid}" \
      metadata.json dist/extension.js
    ${kait2en.installLicenses finalAttrs}

    runHook postInstall
  '';

  passthru = { inherit extensionUuid; };

  meta = kait2en.commonMeta // {
    description = "GNOME Shell indicator for the power measured by the Apple T2 SMC";
  };
})
