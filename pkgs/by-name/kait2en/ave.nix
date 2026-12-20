# Userspace half of the T2's audio/video engine: the driver in `kait2en.modules`
# exposes the device, this daemon opens the sessions and ships the sleep hook
# closing them.
# https://github.com/kaiT2en/KaiT2en-Fedora/tree/main/t2-services/t2-ave
{
  lib,
  kait2en,
  coreutils,
  kmod,
}:
kait2en.mkService {
  version = "0.1.16-unstable-2026-11-29";

  src = kait2en.fetchSource {
    rev = "fd6338bd7c12eb5fdebe9b08bcaa035cca6f586d";
    hash = "sha256-qWpWvElOJaeRY8EitAZP/JVX/eddwbtvpgx5vh5cfCk=";
    root = "t2-services/t2-ave";
    bridgexpc = true;
    # The AVE driver, built by `kait2en.modules`.
    paths = [ "!t2-services/t2-ave/kernel/" ];
  };

  cargoHash = "sha256-A1Ych+V2fU99G9vRr2vNrmNmU9XTCIvYxLngxLiZYUo=";

  integration = true;
  bridge = true;

  # The hook needs `t2remote` and `timeout` on a PATH sleep does not provide.
  postInstall = ''
    substituteInPlace $out/lib/systemd/system/kait2en-t2-remote.service \
      --replace-fail /usr/sbin/modprobe ${lib.getExe' kmod "modprobe"}
    ${kait2en.patchScript {
      path = "$out/libexec/t2-services/sleep.d/t2-ave";
      runtimeInputs = [ coreutils ];
      extraPaths = [ "$out/bin" ];
    }}
  '';

  # It loads the AVE drivers itself, and serves its CLI on a socket directly
  # under `/run`.
  units.system."kait2en-t2-remote.service" = kait2en.sandbox.bridge // {
    ReadWritePaths = [ "/run" ];
    ProtectKernelModules = false;
    CapabilityBoundingSet = [
      "CAP_NET_RAW"
      "CAP_SYS_MODULE"
    ];
    SystemCallFilter = [ "@module" ];
  };

  meta = {
    description = "Apple T2 AVE service daemon";
    mainProgram = "t2remote";
  };
}
