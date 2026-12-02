# brcmfmac and the Broadcom Bluetooth drivers with upstream's patches for the
# chips Apple fits. They tune Wi-Fi streams, power save and resume, add the AWDL
# interface `t2-drop` uses, and fix Bluetooth LE scanning and audio dropouts
# next to 2.4 GHz Wi-Fi. Unlike upstream, brcmfmac drops its debug messages
# unless `debug` asks for them.
# https://github.com/kaiT2en/KaiT2en-Fedora/blob/main/scripts/fedora/install-wireless.sh
{
  lib,
  kait2en,
  # The AWDL interface AirDrop runs over, see `kait2en.drop`.
  awdl ? true,
  # brcmfmac's debug messages, which upstream keeps.
  debug ? false,
}:
let
  brcm80211 = "drivers/net/wireless/broadcom/brcm80211";
  bluetooth = "drivers/bluetooth";

  # The patched drivers and those linking to them, as upstream's installer
  # selects them. The rest of their directories stays in-tree.
  modules = [
    "brcmutil"
    "brcmfmac"
    "brcmfmac-wcc"
    "brcmfmac-cyw"
    "brcmfmac-bca"
    "btbcm"
    "hci_uart"
    "hci_bcm4377"
  ];

  # The AWDL series, which no later patch builds on.
  awdlPatches = [
    "0006-wifi-brcmfmac-move-the-interface_create-definitions-to-fwil_types.h.patch"
    "0007-wifi-brcmfmac-detect-AWDL-support-of-the-firmware.patch"
    "0008-wifi-brcmfmac-create-and-remove-the-AWDL-interface.patch"
    "0009-wifi-brcmfmac-add-the-AWDL-data-path.patch"
    "0010-wifi-brcmfmac-add-vendor-commands-for-AWDL.patch"
    "0011-wifi-brcmfmac-pass-AWDL-frames-and-role-changes-to-user-space.patch"
  ];
in
kait2en.mkPatchedDrivers {
  pname = "kait2en-wireless";

  version = "0.1.16-unstable-2026-11-29";

  src = kait2en.fetchSource {
    rev = "fd6338bd7c12eb5fdebe9b08bcaa035cca6f586d";
    hash = "sha256-x1MJqrGcCVSWuB+F+xhg8VfkAkqITVmoMiut++wE2OM=";
    root = "patches/runtime/wireless";
    # Only tracked, so the check flags a change to what `makeFlags` mirrors.
    paths = [ "scripts/fedora/install-wireless.sh" ];
  };

  skippedPatches = lib.genAttrs awdlPatches (_: !awdl);

  # The parent holds brcmfmac's shared headers and builds brcmutil along,
  # which exports brcmfmac's debug helpers.
  drivers = [
    brcm80211
    bluetooth
  ];

  # The parent turns `CONFIG_BRCMDBG` into `-DDEBUG` for its subdirectories,
  # the C code checks the macro, and brcmsmac is left in-tree.
  makeFlags = [
    "CONFIG_BRCMSMAC="
  ]
  ++ lib.optionals debug [
    "CONFIG_BRCMDBG=y"
    "KCPPFLAGS=-DCONFIG_BRCMDBG=1"
  ];

  postInstall = ''
    find $out/lib/modules -name '*.ko*' \
      ${lib.concatMapStringsSep " " (module: "! -name '${module}.ko*'") modules} -delete
  '';

  meta = {
    description = "Broadcom Wi-Fi and Bluetooth drivers tuned for Apple T2 Macs";
    # brcmfmac is ISC, the Bluetooth drivers GPL-2.0-or-later and hci_bcm4377
    # GPL-2.0-only or MIT, and the patches follow the rest of upstream.
    license = with lib.licenses; [
      isc
      gpl2Plus
      gpl2Only
      mit
      gpl3Plus
    ];
  };
}
