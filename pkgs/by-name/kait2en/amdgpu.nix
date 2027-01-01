# amdgpu with upstream's GMUX runtime PM patches, which let the dGPU sleep in
# D3cold while the iGPU drives the panel and wake for PRIME and external
# displays.
# https://github.com/kaiT2en/KaiT2en-Fedora/blob/main/scripts/fedora/install-gpu-runtime-pm.sh
{
  lib,
  kait2en,
}:
let
  installer = "scripts/fedora/install-gpu-runtime-pm.sh";
  driver = "drivers/gpu/drm/amd/amdgpu";

  # Upstream writes it from a heredoc in its installer, checked in `postPatch`.
  modprobeConfig = "softdep amdgpu pre: t2gmux";
in
kait2en.mkPatchedDrivers {
  pname = "kait2en-amdgpu";

  version = "0.1.16-unstable-2026-12-30";

  src = kait2en.fetchSource {
    rev = "fbe569a5b8b92467114ed172363be9ef3d7bc50e";
    hash = "sha256-TrCrNnXh8VhVvl9OsDGwEj2Ng18hVR0PwGrCxEtnThE=";
    root = "patches/runtime/gpu-runtime-pm";
    paths = [ installer ];
  };

  # Its runtime resume hunk misses the trailing context 7.3 changed.
  fuzzedPatches."0002-drm-amdgpu-Add-Apple-GMUX-runtime-PM-support.patch" = 1;

  drivers = [ driver ];
  # amdgpu builds and includes the rest of the AMD tree through relative paths.
  sources = [ "drivers/gpu/drm/amd" ];

  postPatch = ''
    grep -qxF ${lib.escapeShellArg modprobeConfig} $src/${installer} ||
      { echo "the amdgpu softdep changed upstream, see .agents/skills/kait2en/SKILL.md" >&2; exit 1; }
  '';

  passthru = { inherit modprobeConfig; };

  meta = {
    description = "amdgpu with Apple GMUX runtime power management for Apple T2 Macs";
    # amdgpu itself is MIT, the kernel it links into GPL-2.0-only, and the
    # patches follow the rest of upstream.
    license = with lib.licenses; [
      mit
      gpl2Only
      gpl3Plus
    ];
  };
}
