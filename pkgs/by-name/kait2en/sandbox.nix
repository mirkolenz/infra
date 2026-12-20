# The systemd sandbox of every unit the packages ship, installed with the unit
# as a drop-in, so it applies however the unit is enabled.
# Each unit starts from the strictest settings and only relaxes what it needs.
# List settings start with an empty assignment that drops upstream's, and the
# drop-in sorts after the `overrides.conf` of NixOS, so it alone decides.
# `systemd-analyze security <unit>` scores the result.
{
  lib,
  formats,
  writeShellScript,
  writeText,
  coreutils,
}:
let
  format = formats.systemd { };

  # Opens the attributes of a device, which may be globs, to a group.
  grant = writeShellScript "kait2en-grant" ''
    paths=()

    for attribute in "''${@:3}"; do
      for path in "$2"/$attribute; do
        if [ -e "$path" ]; then
          paths+=("$path")
        fi
      done
    done

    if [ ''${#paths[@]} -gt 0 ]; then
      ${lib.getExe' coreutils "chgrp"} "$1" "''${paths[@]}"
      ${lib.getExe' coreutils "chmod"} g+w "''${paths[@]}"
    fi
  '';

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

    # Without the calls changing identities, capabilities, modules or the
    # clock, and those changing scheduling or resource limits.
    system = user // {
      SystemCallFilter = user.SystemCallFilter ++ [
        "~@privileged"
        "~@resources"
      ];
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
      ProtectClock = true;
      ProtectProc = "invisible";
      ProcSubset = "pid";
      UMask = "0077";
    };
  };

  # Lists in `overrides` add to those of `base`, other values replace them.
  merge =
    base: overrides:
    base
    // lib.mapAttrs (
      name: value: if lib.isList value then base.${name} or [ ] ++ value else value
    ) overrides;

  # The settings of a unit of `kind`, `system` or `user`. System units
  # without capabilities run in a user namespace, which would strip those of
  # the others.
  settings =
    kind: overrides:
    let
      merged = merge defaults.${kind} overrides;
    in
    lib.mapAttrs (_: value: if lib.isList value then [ "" ] ++ value else value) (
      lib.optionalAttrs (kind == "system") { PrivateUsers = merged.CapabilityBoundingSet == [ ]; }
      // merged
    );

  # A user named after the unit in `group`. The empty `User` and `Group` drop
  # upstream's root.
  dynamicUser = group: {
    DynamicUser = true;
    User = "";
    Group = "";
    SupplementaryGroups = [ group ];
  };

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
    dynamicUser
    ;

  # What the daemons on the T2's link add, IPv6 to it alone and netlink for the
  # neighbour lookup. Discovery pings all nodes first, after reading the link's
  # addresses from `/proc/net`.
  bridge = {
    ProcSubset = "all";
    PrivateNetwork = false;
    RestrictAddressFamilies = [
      "AF_INET6"
      "AF_NETLINK"
    ];
    IPAddressAllow = linkLocal;
    RestrictNetworkInterfaces = interface;
  };

  # What the units add that open no sockets at all.
  noSockets.RestrictAddressFamilies = "none";

  # What the daemons reading the input devices through libinput add, which
  # opens them read-write.
  input = {
    PrivateDevices = false;
    DeviceAllow = [ "char-input rw" ];
  };

  # What AirShare's root helpers add, which set up interfaces through
  # NetworkManager, `ip` and nl80211, and read the hostname and write the
  # interface's IPv6 settings under `/proc/sys`.
  airshare = {
    ProcSubset = "all";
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
    ReadWritePaths = [ "/proc/sys/net" ];
  };

  # What the units add that write the devices `installGrants` opens to `group`.
  # Without root, file permissions alone decide what they write.
  sysfs = group: dynamicUser group // { ProtectKernelTunables = false; };

  # Installs udev rules opening devices to `group`, their node if they have one
  # and the `attributes`, which may be globs, on the `action` of the devices
  # `match` selects.
  installGrants =
    group: rules:
    let
      file = writeText "${group}.rules" (
        lib.concatMapStrings (
          {
            match,
            attributes,
            action ? "add",
          }:
          ''
            ACTION=="${action}", ${match}, GROUP="${group}", MODE="0660", RUN+="${grant} ${group} $sys$devpath ${toString attributes}"
          ''
        ) rules
      );
    in
    "install -Dm444 ${file} $out/lib/udev/rules.d/70-${group}.rules\n";

  # Narrows the D-Bus policy of a root helper from every local user to those
  # in `busGroup`.
  restrictBus = file: ''
    substituteInPlace ${file} \
      --replace-fail '<policy context="default">' '<policy group="${busGroup}">'
  '';

  # Installs the sandbox of every service the package ships, with the
  # overrides `units` maps it to by kind, `system` or `user`, and the strictest
  # one otherwise. Every system unit adds `system` first. An override of a unit
  # the package lacks fails the build.
  install =
    {
      units ? { },
      system ? { },
    }:
    let
      base = {
        inherit system;
        user = { };
      };
      overrides = lib.concatMapAttrs (
        kind:
        lib.mapAttrs' (
          name: value: lib.nameValuePair "${kind}/${name}" (dropIn kind (merge base.${kind} value))
        )
      ) units;
    in
    ''
      ${lib.toShellVar "overrides" overrides}
      ${lib.toShellVar "defaults" (lib.mapAttrs dropIn base)}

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
