{
  lib,
  rustPlatform,
  kait2en,
  makeBinaryWrapper,
  udevCheckHook,
}:
# The Rust daemons under `t2-services` and `apps`. Each crate sits in a
# subdirectory of its sparse checkout, which keeps upstream's layout for path
# dependencies reaching out of it.
# Callers declare `version` and `src` so nix-update writes to their files.
lib.extendMkDerivation {
  constructDrv = rustPlatform.buildRustPackage;
  excludeDrvArgNames = [
    "integration"
    "bridge"
    "runtimeInputs"
    "units"
    "userUnits"
    "sysfs"
  ];
  extendDrvArgs =
    finalAttrs:
    {
      # Its `root` is the crate, named `t2-<component>` upstream.
      src,
      # Upstream's units and configuration, from its `install-integration`.
      integration ? false,
      # A daemon on the bridge link, which starts with it instead of waiting for
      # `network-online.target`, see `apple-t2/bridge.nix`.
      bridge ? false,
      # The packages each program, relative to the output, finds on its PATH.
      runtimeInputs ? { },
      # The sandbox overrides of its `system` and `user` units, see `sandbox.nix`.
      units ? { },
      # Its units that belong to the graphical session.
      userUnits ? [ ],
      # The rules of `sandbox.installGrants` for the devices its system units
      # write, which then run without root in the group `passthru.sysfsGroup`.
      sysfs ? [ ],
      nativeBuildInputs ? [ ],
      meta ? { },
      postInstall ? "",
      passthru ? { },
      ...
    }:
    let
      inherit (src) root;
      pname = "kait2en-${lib.removePrefix "t2-" (baseNameOf root)}";
      sysfsGroup = "${pname}-sysfs";
    in
    {
      inherit pname;

      cargoRoot = root;
      buildAndTestSubdir = root;

      nativeBuildInputs = nativeBuildInputs ++ lib.optional (runtimeInputs != { }) makeBinaryWrapper;

      postInstall =
        kait2en.installLicenses finalAttrs
        + ''
          if [ -d $cargoRoot/systemd ]; then
            install -Dm444 -t $out/lib/systemd/system $cargoRoot/systemd/*.service
            substituteInPlace $out/lib/systemd/system/*.service --replace-fail /usr/local/ $out/
          fi
        ''
        # Those a package installs itself are left where it puts them.
        + lib.concatMapStrings (unit: ''
          if [ -e $out/lib/systemd/system/${unit} ]; then
            install -Dm444 -t $out/lib/systemd/user $out/lib/systemd/system/${unit}
            rm $out/lib/systemd/system/${unit}
          fi
        '') userUnits
        + lib.optionalString (userUnits != [ ]) ''
          [ ! -d $out/lib/systemd/system ] || rmdir --ignore-fail-on-non-empty $out/lib/systemd/system
        ''
        + ''

          if [ -d $cargoRoot/dbus ]; then
            install -Dm444 -t $out/share/dbus-1/system.d $cargoRoot/dbus/*.conf
            install -Dm444 -t $out/share/dbus-1/system-services $cargoRoot/dbus/*.service
          fi
        ''
        + lib.optionalString integration ''
          make -C $cargoRoot install-integration PREFIX=$out SYSCONFDIR=$out/etc
        ''
        + lib.optionalString bridge ''
          substituteInPlace $out/lib/systemd/system/*.service \
            --replace-fail ' network-online.target' ""
        ''
        + lib.optionalString (sysfs != [ ]) (kait2en.sandbox.installGrants sysfsGroup sysfs)
        + postInstall
        + lib.concatMapAttrsStringSep "\n" (program: packages: ''
          wrapProgram $out/${program} --prefix PATH : ${lib.makeBinPath packages}
        '') runtimeInputs;

      preFixup = kait2en.sandbox.install {
        inherit units;
        system = lib.optionalAttrs (sysfs != [ ]) (kait2en.sandbox.sysfs sysfsGroup);
      };

      passthru = passthru // lib.optionalAttrs (sysfs != [ ]) { inherit sysfsGroup; };

      nativeInstallCheckInputs = [ udevCheckHook ];
      doInstallCheck = true;

      __structuredAttrs = true;

      meta = kait2en.commonMeta // meta;
    };
}
