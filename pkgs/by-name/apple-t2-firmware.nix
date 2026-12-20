# Wi-Fi and Bluetooth firmware for the Broadcom chips of T2 Macs. There is no
# free firmware and Apple does not allow redistribution, so it comes out of a
# macOS recovery image, which only ever lands in the local store.
# Both derivations need a system feature that only the hosts using the firmware
# advertise, so no other machine can build what contains it, nor push it to a cache.
# https://wiki.t2linux.org/guides/wifi-bluetooth/ (method 5)
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  python3,
  dmg2img,
  _7zz,
  asahi-firmware,
}:
let
  # The chips of every T2 Mac. Asahi's scripts target Apple Silicon and assert
  # on any board name they cannot parse, so they only see these. Tahoe no longer
  # ships the C-4355 of the MacBook Air 2018 and 2019.
  boards = [
    "C-4355__s-C1"
    "C-4364__s-B2"
    "C-4364__s-B3"
    "C-4377__s-B3"
  ];

  localOnly = {
    requiredSystemFeatures = [ "apple-t2-firmware" ];
    allowSubstitutes = false;
    preferLocalBuild = true;
  };

  macrecovery = fetchFromGitHub {
    owner = "acidanthera";
    repo = "OpenCorePkg";
    tag = "1.0.4";
    hash = "sha256-hgptkOXE96nwiBb11ZtuH2err3lemd3y4QJCnY8v1sY=";
    sparseCheckout = [ "Utilities/macrecovery" ];
  };

  # The firmware tree of the recovery image, pinned by hash rather than the
  # whole image. macrecovery checks the image against Apple's signed chunklist.
  # https://github.com/kholia/OSX-KVM/blob/4c378a4b5e0b219783683012bec680325eb40719/fetch-macOS-v2.py#L547
  recovery = stdenvNoCC.mkDerivation {
    name = "macos-tahoe-firmware";
    inherit (localOnly) requiredSystemFeatures allowSubstitutes preferLocalBuild;

    nativeBuildInputs = [
      python3
      dmg2img
      _7zz
    ];

    buildCommand = ''
      python3 ${macrecovery}/Utilities/macrecovery/macrecovery.py download \
        -o . -b Mac-CFF7D910A743CAAF -m 00000000000000000 -os default
      dmg2img -s BaseSystem.dmg base.img
      rm BaseSystem.dmg

      firmware="macOS Base System/usr/share/firmware"
      7zz x -bd -bso0 -bsp0 base.img "$firmware/bluetooth/*" \
        ${lib.concatMapStringsSep " " (board: "\"$firmware/wifi/${board}/*\"") boards}

      mkdir $out
      mv "$firmware"/{wifi,bluetooth} $out/
    '';

    outputHashMode = "recursive";
    outputHash = "sha256-PcOrlgTyUNZanHgJ0JY4+Brlx1q9iPf0Czj3eh/hBgs=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "apple-t2-firmware";
  version = "tahoe";
  inherit (localOnly) requiredSystemFeatures allowSubstitutes preferLocalBuild;

  nativeBuildInputs = [ asahi-firmware ];

  # Both scripts write a tarball rooted at `brcm/`, which hardlinks duplicates.
  buildCommand = ''
    mkdir wifi bluetooth
    get-wifi ${recovery}/wifi wifi
    get-bluetooth ${recovery}/bluetooth bluetooth

    mkdir -p $out/lib/firmware
    for kind in wifi bluetooth; do
      tar -xf $kind/firmware.tar -C $out/lib/firmware
    done
  '';

  meta = {
    description = "Wi-Fi and Bluetooth firmware for Macs with an Apple T2 security chip";
    license = lib.licenses.unfree;
    platforms = lib.platforms.linux;
    # CI lacks the system feature, so it must not try.
    hydraPlatforms = [ ];
  };
}
