# The systemd sandbox of every unit the packages ship, installed with the unit
# as a drop-in, so it applies however the unit is enabled.
# Each unit starts from the strictest settings and only relaxes what it needs.
# List settings start with an empty assignment that drops upstream's, and the
# drop-in sorts after the `overrides.conf` of NixOS, so it alone decides.
# `systemd-analyze security <unit>` scores the result.
{
  lib,
  formats,
}:
let
  format = formats.systemd { };

  # Without the module's slice, the units still deny every other address.
  slice = "kait2en";
  linkLocal = [
    "link-local"
    "multicast"
  ];
  busGroup = "kait2en-airshare";
  interface = "t2bridge";

  defaults = rec {
    # What the user manager can apply too, all of it through seccomp.
    user = {
      NoNewPrivileges = true;
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      RestrictNamespaces = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      SystemCallArchitectures = "native";
      # Sockets from io_uring escape `RestrictAddressFamilies` before systemd 263.
      SystemCallFilter = [
        "@system-service"
        "~io_uring_enter io_uring_register io_uring_setup"
      ];
      SystemCallErrorNumber = "EPERM";
      RestrictAddressFamilies = [ "AF_UNIX" ];
    };

    system = user // {
      Slice = "${slice}.slice";
      IPAddressDeny = "any";
      PrivateNetwork = true;
      CapabilityBoundingSet = [ ];
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      DevicePolicy = "closed";
      ProtectHostname = true;
      ProtectKernelLogs = true;
      ProtectKernelModules = true;
      ProtectKernelTunables = true;
      ProtectControlGroups = true;
      ProtectProc = "invisible";
      UMask = "0077";
    };
  };

  # The settings of a unit of `kind`, `system` or `user`. Lists in `overrides`
  # add to the defaults, other values replace them.
  settings =
    kind: overrides:
    let
      base = defaults.${kind};
    in
    lib.mapAttrs (_: value: if lib.isList value then [ "" ] ++ value else value) (
      base
      // lib.mapAttrs (
        name: value: if lib.isList value then base.${name} or [ ] ++ value else value
      ) overrides
    );

  dropIn =
    kind: overrides:
    format.generate "sandbox.conf" {
      Service = settings kind overrides;
    };
in
{
  inherit
    slice
    linkLocal
    interface
    busGroup
    settings
    ;

  # What the daemons on the T2's link add, IPv6 to it alone and netlink for the
  # neighbour lookup. Discovery pings all nodes first.
  bridge = {
    PrivateNetwork = false;
    RestrictAddressFamilies = [
      "AF_INET6"
      "AF_NETLINK"
    ];
    IPAddressAllow = linkLocal;
    RestrictNetworkInterfaces = interface;
  };

  # What the daemons reading the input devices through libinput add.
  input = {
    PrivateDevices = false;
    DeviceAllow = [ "char-input r" ];
  };

  # What AirShare's root helpers add, which set up interfaces through
  # NetworkManager, `ip` and nl80211.
  airshare = {
    PrivateNetwork = false;
    RestrictAddressFamilies = [
      "AF_INET"
      "AF_INET6"
      "AF_NETLINK"
    ];
    CapabilityBoundingSet = [
      "CAP_NET_ADMIN"
      "CAP_NET_RAW"
    ];
    ProtectSystem = "full";
    ReadWritePaths = [ "/proc/sys/net" ];
  };

  # Narrows the D-Bus policy of a root helper from every local user to those
  # in `busGroup`.
  restrictBus = file: ''
    substituteInPlace ${file} \
      --replace-fail '<policy context="default">' '<policy group="${busGroup}">'
  '';

  # Installs the sandbox of every service the package ships, with the
  # overrides `units` maps it to by kind, `system` or `user`, and the strictest
  # one otherwise. An override of a unit the package lacks fails the build.
  install =
    units:
    let
      overrides = lib.concatMapAttrs (
        kind: lib.mapAttrs' (name: value: lib.nameValuePair "${kind}/${name}" (dropIn kind value))
      ) units;
    in
    ''
      ${lib.toShellVar "overrides" overrides}
      ${lib.toShellVar "defaults" (lib.mapAttrs (kind: _: dropIn kind { }) defaults)}

      for kind in system user; do
        for unit in $out/lib/systemd/$kind/*.service; do
          [ -e "$unit" ] || continue
          path=$kind/$(basename "$unit")
          install -Dm444 "''${overrides[$path]:-''${defaults[$kind]}}" "$unit.d/sandbox.conf"
          unset "overrides[$path]"
        done
      done

      for path in "''${!overrides[@]}"; do
        echo "the sandbox of $path names no unit of the package" >&2
        exit 1
      done
    '';
}
