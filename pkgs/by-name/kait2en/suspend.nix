# The BCM4350 Wi-Fi of the MacBookPro14,1 does not survive S3: this unloads its
# driver before sleep and restores it after resume, other Macs are left alone.
# https://github.com/kaiT2en/KaiT2en-Fedora/blob/main/scripts/fedora/kait2en-suspend.sh
{
  lib,
  kait2en,
  coreutils,
  kmod,
}:
let
  script = "scripts/fedora/kait2en-suspend.sh";
  installer = "scripts/fedora/install-suspend-service.sh";

  program = "${placeholder "out"}/bin/kait2en-suspend";
  unit = lib.generators.toINI { } {
    Unit = {
      Description = "Kait2en T2 suspend and resume hardware fixes";
      Before = "sleep.target";
      After = "NetworkManager.service t2-services-suspend.service";
      StopWhenUnneeded = true;
    };
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      TimeoutStopSec = 150;
      ExecStart = "${program} pre";
      ExecStop = "${program} post";
    };
  };
in
kait2en.mkScript {
  pname = "kait2en-suspend";

  version = "0.1.16-unstable-2026-11-29";

  src = kait2en.fetchSource {
    rev = "fd6338bd7c12eb5fdebe9b08bcaa035cca6f586d";
    hash = "sha256-rscExhVrj/Hve3QXrSyW18g7xQalfG8i9BsRPqQ0UM8=";
    # The installer is only tracked, so the check flags a change to the unit
    # it writes, which `unit` mirrors.
    paths = [
      script
      installer
    ];
  };

  inherit script;

  runtimeInputs = [
    coreutils
    kmod
  ];

  postInstall = ''
    mkdir -p $out/lib/systemd/system
    printf '%s' ${lib.escapeShellArg unit} > $out/lib/systemd/system/kait2en-suspend.service
  '';

  # It unloads and loads the Wi-Fi driver, and keeps which in its state.
  units.system."kait2en-suspend.service" = kait2en.sandbox.noSockets // {
    # modprobe reads the driver's options from `/proc/cmdline`.
    ProcSubset = "all";
    ProtectKernelModules = false;
    CapabilityBoundingSet = [ "CAP_SYS_MODULE" ];
    SystemCallFilter = [ "@module" ];
    RuntimeDirectory = "kait2en-suspend";
  };

  meta = {
    description = "Reload the Broadcom Wi-Fi driver across suspend on Apple T2 Macs";
    mainProgram = "kait2en-suspend";
  };
}
