# i915 with upstream's patches for PSR on Apple panels and the gmux brightness
# restore of dual GPU MacBook Pros.
# https://github.com/kaiT2en/KaiT2en-Fedora/blob/main/scripts/fedora/install-i915.sh
{
  lib,
  kait2en,
}:
kait2en.mkPatchedDrivers {
  pname = "kait2en-i915";

  version = "0.1.16-unstable-2026-12-30";

  src = kait2en.fetchSource {
    rev = "fbe569a5b8b92467114ed172363be9ef3d7bc50e";
    hash = "sha256-DpaAQXnbxUaFRYnNyuoUMgNq3QdQNXoDaaN/XUkrmDk=";
    root = "patches/runtime/i915";
    # Only tracked, so the check flags a change to what is built.
    paths = [ "scripts/fedora/install-i915.sh" ];
  };

  # Its quirk enum and hook land past the entries 7.3 added.
  fuzzedPatches."0002-drm-i915-backlight-restore-the-gmux-brightness-on-T2-MacBook-Pros.patch" = 3;

  drivers = [ "drivers/gpu/drm/i915" ];
  # i915 reaches outside its directory only for the IPS header.
  sources = [ "drivers/platform/x86/intel_ips.h" ];

  # Like upstream, the other module of the directory stays in-tree.
  makeFlags = [ "CONFIG_DRM_I915_GVT_KVMGT=" ];

  meta = {
    description = "Intel graphics driver with Apple panel PSR and gmux brightness fixes for Apple T2 Macs";
    # i915 itself is MIT, the kernel it links into GPL-2.0-only, and the patches
    # follow the rest of upstream.
    license = with lib.licenses; [
      mit
      gpl2Only
      gpl3Plus
    ];
  };
}
