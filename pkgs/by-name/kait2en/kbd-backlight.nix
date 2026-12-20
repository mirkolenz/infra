# Fades the keyboard backlight out after a while without keyboard, trackpad or
# Touch Bar input and back in with the next, through UPower so GNOME's slider
# follows. It took this over from the Touch Bar daemon.
# https://github.com/kaiT2en/KaiT2en-Fedora/tree/main/apps/t2-kbd-backlight
{
  kait2en,
  libinput,
  pkg-config,
  udev,
}:
kait2en.mkService {
  version = "0.1.16-unstable-2026-11-29";

  src = kait2en.fetchSource {
    rev = "fd6338bd7c12eb5fdebe9b08bcaa035cca6f586d";
    hash = "sha256-z6XhRWzuim6j8pxj86ZFQuMP3mRxB4MpBp7VjPyjwUg=";
    root = "apps/t2-kbd-backlight";
  };

  cargoHash = "sha256-yIKB/kJGIei08yHm3DroSYZ8+JIrz2lAlXNoprf3u7w=";

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    libinput
    udev
  ];

  # It reads the input devices through libinput and talks to UPower and
  # logind, which both serve any user.
  units.system."t2-kbd-backlight.service" =
    kait2en.sandbox.input
    // kait2en.sandbox.dynamicUser "input"
    // {
      PrivateNetwork = false;
      RestrictAddressFamilies = [ "AF_NETLINK" ];
    };

  meta = {
    description = "Keyboard backlight idle timeout for Apple T2 MacBooks";
    mainProgram = "t2-kbd-backlight";
  };
}
