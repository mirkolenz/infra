# Draws the Touch Bar itself instead of Apple's firmware row: dark until it is
# touched or Fn is pressed, with a media and an F-key row, the Touch ID prompt
# and haptic feedback. It replaces tiny-dfr, which its DRM setup derives from.
# https://github.com/kaiT2en/KaiT2en-Fedora/tree/main/apps/t2-touchbar
{
  lib,
  kait2en,
  adwaita-fonts,
  cantarell-fonts,
  coreutils,
  inter,
  libinput,
  noto-fonts,
  noto-fonts-cjk-sans,
  pkg-config,
  systemd,
  udev,
  wireplumber,
}:
kait2en.mkService {
  version = "0.1.16-unstable-2026-11-29";

  src = kait2en.fetchSource {
    rev = "fd6338bd7c12eb5fdebe9b08bcaa035cca6f586d";
    hash = "sha256-pXXEW/uDH/DUg7L6Od8zUbnnV5++LYRHD35Df3Wmgfc=";
    root = "apps/t2-touchbar";
  };

  cargoHash = "sha256-kAg9NTjw2RIV5lUPu43YyJ3bB8Rp+DNYCgOfUu9IH80=";

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    libinput
    udev
  ];

  # The renderer opens the font files directly.
  postPatch = ''
    substituteInPlace "$cargoRoot/src/renderer.rs" \
      --replace-fail /usr/share/fonts/adwaita-sans-fonts/AdwaitaSans-Regular.ttf \
        ${adwaita-fonts}/share/fonts/Adwaita/AdwaitaSans-Regular.ttf \
      --replace-fail /usr/share/fonts/rsms-inter-vf-fonts/InterVariable.ttf \
        ${inter}/share/fonts/truetype/InterVariable.ttf \
      --replace-fail /usr/share/fonts/abattis-cantarell-vf-fonts/Cantarell-VF.otf \
        ${cantarell-fonts}/share/fonts/cantarell/Cantarell-VF.otf \
      --replace-fail /usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc \
        ${noto-fonts-cjk-sans}/share/fonts/opentype/noto-cjk/NotoSansCJK-VF.otf.ttc \
      --replace-fail '/usr/share/fonts/google-noto-vf/NotoSansArmenian[wght].ttf' \
        ${noto-fonts}/share/fonts/noto/NotoSansArmenian.ttf \
      --replace-fail '/usr/share/fonts/google-noto-vf/NotoSansGeorgian[wght].ttf' \
        ${noto-fonts}/share/fonts/noto/NotoSansGeorgian.ttf \
      --replace-fail '/usr/share/fonts/google-noto-vf/NotoSansEthiopic[wght].ttf' \
        ${noto-fonts}/share/fonts/noto/NotoSansEthiopic.ttf

    substituteInPlace $cargoRoot/integration/udev/99-zz-kait2en-touchbar.rules \
      --replace-fail /bin/chgrp ${lib.getExe' coreutils "chgrp"} \
      --replace-fail /bin/chmod ${lib.getExe' coreutils "chmod"}
  '';

  # The attach unit only switches the panel while the daemon is enabled, which
  # here it is whenever the units are installed at all. Upstream's user unit
  # for the daemon and its polkit rule put the user in the group of its devices,
  # `apple-t2/touchbar.nix` replaces both. tiny-dfr's MIT notice goes next to
  # the ones `installLicenses` ships.
  postInstall = ''
    install -Dm444 -t $out/lib/udev/rules.d \
      $cargoRoot/integration/udev/99-zz-kait2en-touchbar.rules
    cp -r $cargoRoot/integration/systemd $out/lib/systemd
    rm $out/lib/systemd/user/kait2en-touchbar.service
    substituteInPlace $out/lib/systemd/system/*.service \
      --replace-fail /usr/local/bin/kait2en-touchbar $out/bin/kait2en-touchbar
    substituteInPlace $out/lib/systemd/user/kait2en-touchbar-panel.service \
      --replace-fail ConditionGroup=kait2en-touchbar ""
    substituteInPlace $out/lib/systemd/system/kait2en-touchbar-attach.service \
      --replace-fail 'ExecCondition=/usr/bin/systemctl --global is-enabled --quiet kait2en-touchbar.service' ""
    substituteInPlace $out/lib/systemd/system/kait2en-touchbar-attach.service \
      $out/lib/systemd/user/kait2en-touchbar-panel.service \
      --replace-fail /usr/bin/systemctl ${lib.getExe' systemd "systemctl"}
    install -Dm444 -t $out/share/licenses/kait2en-touchbar \
      $cargoRoot/THIRD-PARTY-NOTICES.md
  '';

  # It reads the volume levels through `wpctl`.
  runtimeInputs."bin/kait2en-touchbar" = [ wireplumber ];

  # The panel units reset the panel through usbfs and switch its USB
  # configuration in sysfs.
  sysfs = [
    {
      match = ''SUBSYSTEM=="usb", ATTR{idVendor}=="05ac", ATTR{idProduct}=="8302"'';
      attributes = [ "bConfigurationValue" ];
    }
  ];

  units.system =
    lib.genAttrs [ "kait2en-touchbar-attach.service" "kait2en-touchbar-session@.service" ]
      (_: {
        PrivateDevices = false;
        DeviceAllow = [ "char-usb_device rw" ];
      });

  meta = {
    description = "Touch Bar daemon for Macs with an Apple T2 security chip";
    mainProgram = "kait2en-touchbar";
    license = with lib.licenses; [
      gpl3Plus
      mit
    ];
  };
}
