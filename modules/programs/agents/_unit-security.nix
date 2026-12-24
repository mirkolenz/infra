# Scores the systemd units of a NixOS configuration or a NixOS test in any flake,
# and profiles them with shh during the script of a NixOS test.
# The `unit-security` command passes its arguments as one JSON string, see the `my-harden` skill.
{ args }:
let
  params = builtins.fromJSON args;
  inherit (params)
    flake
    target
    path
    profile
    mode
    units
    ;
  outputs = builtins.getFlake flake;

  # A host of `nixosConfigurations`, or else the attribute path of a NixOS test,
  # whose node brings the fakes and credentials its services need.
  nixos = outputs.nixosConfigurations.${target} or null;
  test = builtins.foldl' (set: name: set.${name}) outputs path;
  pkgs = if nixos != null then nixos.pkgs else test.config.hostPkgs;
  inherit (pkgs) lib;

  nodes = lib.attrNames test.config.nodes;
  node =
    if params.node != null then
      params.node
    else if lib.length nodes == 1 then
      lib.head nodes
    else
      throw "the test has the nodes ${toString nodes}, name one with -n";
  config = if nixos != null then nixos.config else test.config.nodes.${node};

  # every enabled service unless the caller names units, including those that only extend an upstream unit.
  # Templates need an instance, which the caller has to name.
  services =
    if units != [ ] then
      map (unit: lib.removeSuffix ".service" unit + ".service") units
    else
      lib.attrNames (
        lib.filterAttrs (
          name: unit: unit.enable && lib.hasSuffix ".service" name && !lib.hasSuffix "@.service" name
        ) config.systemd.units
      );
  names = map (lib.removeSuffix ".service") services;

  # The units to score with their drop-ins, as `nixos/modules/system/boot/systemd.nix` generates them,
  # since all units of a host would build most of its system.
  utils = import (pkgs.path + "/nixos/lib/utils.nix") { inherit lib config pkgs; };
  unitTree = utils.systemdUtils.lib.generateUnits {
    type = "system";
    units = lib.filterAttrs (
      name: unit:
      unit.enable && lib.any (service: name == service || lib.hasPrefix "${service}.d/" name) services
    ) config.systemd.units;
    upstreamUnits = lib.filter (
      service: lib.pathExists "${config.systemd.package}/example/systemd/system/${service}"
    ) services;
    # the system type links remote-fs.target into it
    upstreamWants = [ "multi-user.target.wants" ];
  };

  # Runs the units under strace through drop-ins in /run/systemd/system, before the script of the test.
  # The merge step of shh would fail on the stop of an instance that ran without its drop-in,
  # and shh leaves the reload to the caller when it does not restart the unit.
  shhStart = /* python */ ''
    ${node}.start()
    ${node}.wait_for_unit("multi-user.target")
    ${node}.succeed("systemctl stop ${lib.escapeShellArgs names}")
    ${lib.concatMapStrings (name: ''
      ${node}.succeed("shh service start-profile --no-restart --mode ${mode} ${name}")
    '') names}
    ${node}.succeed("systemctl daemon-reload")
    ${node}.succeed("systemctl start ${lib.escapeShellArgs names}")
  '';

  shhFinish = lib.concatMapStrings (name: ''
    (${node}.out_dir / "${name}.service.conf").write_text(${node}.execute("shh service finish-profile --no-restart ${name} 2>&1")[1])
  '') names;
in
{
  # systemd-analyze reads the units with their drop-ins from /etc/systemd/system and
  # creates /run/systemd even offline, so it runs in a root of its own with both in place.
  score =
    pkgs.runCommand "unit-security-score"
      {
        nativeBuildInputs = [
          config.systemd.package
          pkgs.bubblewrap
        ];
        units = services;
      }
      ''
        # the manual pages and portable profiles of the systemd version that the units run with
        mkdir $out
        ln -s ${config.systemd.package.man}/share/man $out/man
        ln -s ${config.systemd.package}/lib/systemd/portable/profile $out/profiles

        for unit in $units; do
            bwrap --unshare-user --uid 0 --gid 0 \
              --ro-bind /nix /nix --proc /proc --dev /dev --tmpfs /run --tmpfs /tmp \
              --symlink ${unitTree} /etc/systemd/system \
              systemd-analyze security --offline=true --no-pager ${
                lib.optionalString (profile != null) "--profile=${profile}"
              } "$unit" > "$out/$unit"
        done
      '';

  # The test script merges as lines, so the profiling wraps the script of the test.
  shh =
    lib.throwIf (nixos != null) "shh takes the attribute path of a NixOS test, not a host" test.extend
      {
        modules = [
          {
            nodes.${node} =
              { pkgs, ... }:
              {
                environment.systemPackages = [ pkgs.shh ];
                # shh reads /proc/sys inside the unit, which ProcSubset=pid hides
                systemd.services =
                  lib.genAttrs (lib.filter (lib.flip lib.hasAttr config.systemd.services) names)
                    (_: {
                      serviceConfig.ProcSubset = lib.mkForce "all";
                    });
              };
            testScript = lib.mkMerge [
              (lib.mkBefore shhStart)
              (lib.mkAfter shhFinish)
            ];
          }
        ];
      };
}
