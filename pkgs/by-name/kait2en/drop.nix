# AirDrop over AWDL, which the Apple firmware runs once the patched brcmfmac of
# `kait2en.wireless` creates its interface. A root daemon on D-Bus activation
# that `kait2en.airshare` talks to.
# https://github.com/kaiT2en/KaiT2en-Fedora/tree/main/apps/t2-drop
{
  kait2en,
  iproute2,
  networkmanager,
}:
kait2en.mkService {
  version = "0.1.16-unstable-2026-11-29";

  src = kait2en.fetchSource {
    rev = "fd6338bd7c12eb5fdebe9b08bcaa035cca6f586d";
    hash = "sha256-UeiMqLQb8nHiZnRrR7KyVmhq9lk2WVWTIv/s3omOsR0=";
    root = "apps/t2-drop";
  };

  cargoHash = "sha256-lQeS2UkRIQj4c7yx9fApOc4GZfSi2c665hb4bywgMwo=";

  # Upstream lets every local user search and receive through the root
  # daemon, here only the group `apple-t2/airshare.nix` declares.
  postInstall = ''
    ${kait2en.sandbox.restrictBus "$out/share/dbus-1/system.d/org.t2drop.conf"}
  '';

  # It sets up the AWDL interface through both.
  runtimeInputs."bin/t2drop" = [
    iproute2
    networkmanager
  ];

  passthru.port = 8770;

  # It brings up AWDL through NetworkManager, `ip` and nl80211, talks
  # link-local over it alone, and hands received files to the user's agent as
  # memfds.
  units.system."t2-drop.service" = kait2en.sandbox.airshare // {
    RestrictAddressFamilies = kait2en.sandbox.airshare.RestrictAddressFamilies ++ [ "AF_BLUETOOTH" ];
    IPAddressAllow = kait2en.sandbox.linkLocal;
  };

  meta = {
    description = "AirDrop daemon for Macs with an Apple T2 security chip";
    mainProgram = "t2drop";
  };
}
