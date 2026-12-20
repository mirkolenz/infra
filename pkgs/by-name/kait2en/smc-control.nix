# Shows the fans, temperatures, power figures and battery state `t2smc`
# exposes. Its daemon lifts the charge limit for a full charge from time to
# time, like powerd on macOS, so the battery gauge can recalibrate.
# https://github.com/kaiT2en/KaiT2en-Fedora/tree/main/apps/t2-smc-control
{
  lib,
  kait2en,
  util-linux,
}:
kait2en.mkGtkApp {
  appId = "org.t2smccontrol.gtk";
  version = "0.1.16-unstable-2026-11-29";

  src = kait2en.fetchSource {
    rev = "fd6338bd7c12eb5fdebe9b08bcaa035cca6f586d";
    hash = "sha256-G8s9kF+4bRZqB7+d8jTl5Y3bLLlu7JTMeb/UnCVq3Fg=";
    root = "apps/t2-smc-control";
    logos = [ "src/main.rs" ];
  };

  cargoHash = "sha256-COrLe22eXodTxjUp0zj9dAY8kYHRtt3IY62MOQqhGhI=";

  # Run through pkexec, which does not search a PATH.
  postPatch = ''
    substituteInPlace $cargoRoot/src/main.rs \
      --replace-fail /usr/sbin/hwclock ${lib.getExe' util-linux "hwclock"}
  '';

  # The charge limit its daemon lifts.
  sysfs = [
    {
      match = ''SUBSYSTEM=="hwmon", ATTR{name}=="t2smc"'';
      attributes = [ "battery_charge_limit_suspended" ];
    }
  ];

  units.system."t2-smc-gaugingd.service" = kait2en.sandbox.noSockets // {
    StateDirectory = "t2-smc-control";
  };

  meta = {
    description = "Apple T2 SMC sensor and battery viewer";
    mainProgram = "t2-smc-control";
  };
}
