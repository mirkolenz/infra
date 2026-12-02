# Shows the device tree with the runtime power state of every node, and through
# a polkit helper the PCI power management capabilities and display lanes only
# root can read.
# https://github.com/kaiT2en/KaiT2en-Fedora/tree/main/apps/t2-power-explorer
{
  kait2en,
  hwdata,
  coreutils,
  gawk,
  gnused,
}:
kait2en.mkGtkApp {
  appId = "org.t2powerexplorer.gtk";
  version = "0.1.16-unstable-2026-11-29";

  src = kait2en.fetchSource {
    rev = "fd6338bd7c12eb5fdebe9b08bcaa035cca6f586d";
    hash = "sha256-LqO7G3fK4zX04LNSSI48x+PZRzPu0/uKHml75mgBWTI=";
    root = "apps/t2-power-explorer";
    logos = [ "src/ui.rs" ];
  };

  cargoHash = "sha256-cOvd2X9lUr0YKwRNzWnpECQ6iVRRvXmFML2aYeuM0go=";

  # The polkit action only covers the helper at the exact path pkexec runs.
  postPatch = ''
    substituteInPlace $cargoRoot/src/collector.rs \
      --replace-fail /usr/share/hwdata/pci.ids ${hwdata}/share/hwdata/pci.ids
    substituteInPlace $cargoRoot/src/diagnostics.rs $cargoRoot/org.t2powerexplorer.policy \
      --replace-fail /usr/local/libexec/ $out/libexec/
  '';

  postInstall = ''
    install -Dm555 -t $out/libexec $cargoRoot/t2-power-explorer-status
    ${kait2en.patchScript {
      path = "$out/libexec/t2-power-explorer-status";
      runtimeInputs = [
        coreutils
        gawk
        gnused
      ];
    }}
    install -Dm444 -t $out/share/polkit-1/actions $cargoRoot/org.t2powerexplorer.policy
    # Upstream runs the helper as root without asking.
    substituteInPlace $out/share/polkit-1/actions/org.t2powerexplorer.policy \
      --replace-fail '<allow_active>yes</allow_active>' '<allow_active>auth_admin_keep</allow_active>'
  '';

  meta = {
    description = "Apple T2 device power state explorer";
    mainProgram = "t2-power-explorer";
  };
}
