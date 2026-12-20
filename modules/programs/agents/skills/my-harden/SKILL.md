---
name: my-harden
description: |
  Hardens the systemd services of a NixOS host or NixOS test in any flake, and measures each step with systemd-analyze and a NixOS test.
  The argument names the flake, the target, and the units, and defaults to the hosts of the current flake.
  Use when the user asks to harden, sandbox, or score systemd services.
---

Make each service as strict as it can be while it still works.
Take every setting from systemd or NixOS, never from memory.
Let measurements decide: the offline score shows the exposure, and a NixOS test shows if the service still works.

## Tools

`unit-security` builds on the Linux builder, so it also works on macOS.
It reads the flake through `builtins.getFlake`, so `git add` new files first.

```sh
# offline score of every enabled service, or of the units you name, in seconds
unit-security score [-f <flake>] [-p <profile>] <target> [<unit>...]

# options that shh suggests for the units, while the script of the test runs, in minutes
unit-security shh [-f <flake>] [-m standard|generic|aggressive] <test> <unit>...

# the NixOS test itself, which shows if the services still work, in minutes
nix build --print-build-logs <flake>#<test>
```

The target of `score` is a host in `nixosConfigurations`, or the attribute path of a NixOS test, such as `checks.x86_64-linux.vm`.
`-n` names the node of a test that runs the units, if the test has more than one node.
Both commands print the path of their result as the last line.

A test is the only way to run the services, because a host in a VM has no secrets and no real hardware.
The test of a module in nixpkgs is `legacyPackages.x86_64-linux.nixosTests.<name>` of the flake `nixpkgs`.
The log of a test holds the full journal of each node, so search it for the unit when the test fails.
The driver waits up to 15 minutes for each step.
Thus run the test in the background, and stop it once the journal shows that the unit failed.

## Sources

The output of `score` holds the sources for the systemd version that the units run with.

- A file for each unit holds the output of `systemd-analyze security`, with the exposure that systemd gives each check.
  Work through the open checks from the highest exposure down.
- `man/` holds the manual pages of systemd.
  Before you apply a setting, read its entry in `systemd.exec(5)` or `systemd.resource-control(5)`, because the entry names what the setting breaks.
- `profiles/` holds the portable profiles of systemd: `default`, `nonetwork`, `strict`, and `trusted`.
  They are the baselines that systemd defines itself.
  `score -p <profile>` shows the exposure of the units with a profile applied.

```sh
man -l <dir>/man/man5/systemd.exec.5.gz
```

NixOS adds `systemd.services.<name>.confinement`, which runs a unit in a chroot that holds only its store paths.
It is the way to satisfy `RootDirectory=` on NixOS.
Read its options in `nixos/modules/security/systemd-confinement.nix` of the nixpkgs of the target, which `nix eval --raw <flake>#nixosConfigurations.<host>.pkgs.path` shows.

## Profiles

A profile replaces many settings with one drop-in, and follows each systemd update.
Use the strictest profile whose score and VM run are acceptable, then relax only what the unit needs.

Add the file of the profile through `systemd.packages`, as the confinement module of NixOS does with its own drop-in.
NixOS merges the drop-in directories of packages with its own `overrides.conf`, which a drop-in in `systemd.units` would collide with.

```nix
systemd.packages = [
  (pkgs.linkFarm "<unit>-profile" {
    "lib/systemd/system/<unit>.d/10-profile.conf" =
      "${config.systemd.package}/lib/systemd/portable/profile/<profile>/service.conf";
  })
];
```

Drop-ins override the unit file, and systemd applies them in lexicographic order, see `systemd.unit(5)`.
For a unit from a package, NixOS writes `serviceConfig` to `overrides.conf`, which sorts after `10-profile.conf`, so `serviceConfig` relaxes the profile.
For a unit that NixOS writes in full, `serviceConfig` cannot relax the profile, and `overrideStrategy = "asDropin"` removes the unit.
There, put each relaxation in a second drop-in whose name sorts after `10-profile.conf`.
Write a comment that tells why the unit needs each relaxation.
The profiles are for portable services, so read each line of the profile before you use it.

## Steps

1. Run `score` on the target to find the units with the highest exposure.
   Ask the user which units to harden if the argument names none.
2. Find the module that defines each unit, and the place for the change.
   Change an own module directly.
   For a module of nixpkgs, put the hardening in a module of the flake that the host imports.
   Tell the user about a possible upstream change.
3. Find the test that imports the changed module, see Pin, and run it once without changes to get the baseline.
   A failure in the baseline is not a result of the hardening, so note it.
   If the needs of a unit are not clear, run `shh` now, see Shh.
4. Apply a profile, see Profiles.
   Then close the open checks that remain, one at a time.
5. Check each change with `score`, which needs no VM.
   Run the test once for all changes of a unit.
6. If the test shows a new failure, read the journal of the unit in its log and relax only the one setting that caused it.
7. Make the result permanent in the test, see Pin.

## Shh

Use `shh` on units that are not hardened yet, when their needs are not clear.
shh runs the units under strace while the script of the test runs, and then prints the options that it suggests.
Its options apply only to the code paths that the script of the test used.
Use them as a hint, and check each one with the test.
If a unit fails under strace, the test fails, because shh saw only the failure.
shh cannot profile a unit with `Type=notify-reload`, such as `sshd.service`, since systemd stops it at start.
shh also fails for a test that restarts the node, because the restart removes its drop-ins.
It fails for a test that checks the exposure of the unit too, because the profiling raises the exposure.

## Pin

A test checks the hardening only if its node imports the module with the hardening.
For a module of nixpkgs, add a check to the flake that extends the test of nixpkgs with that module.

```nix
checks.<system>.<name> = nixosTests.<name>.extendNixOS { module = <module with the hardening>; };
```

Add a line to the script of the test that fails when the exposure goes up again.
`--threshold` compares ten times the exposure, so a unit with the exposure 1.1 passes `--threshold=11`.

```python
machine.succeed("systemd-analyze security --no-pager --threshold=11 <unit>... >&2")
```

To prove a denial, add a oneshot unit with the same settings to that test, which tries the denied action.
Make a new test only if the user agrees, and only for a flake that has no VM test.

## Limits

- The offline score skips templates such as `foo@.service`, and cannot load their instances.
- Containers cannot apply the namespace settings, so use a test with QEMU `nodes`, not `containers`.
- The score counts only the settings of systemd, see `systemd-analyze(1)`.
  Never add a setting that the unit does not need only to lower the score.

## Output

A table of each unit with its exposure before and after, the profile and settings that it got, and each exception with its reason.
