# KaiT2en

Support for Macs with an Apple T2 security chip, a modified version based on [KAIT2EN](https://github.com/kaiT2en/KaiT2en-Fedora).
Each package explains itself in its header, the NixOS module lives in `modules/hardware/apple-t2`.
This file records the packaging decisions, updating is covered by the `kait2en` skill in `.agents/skills/kait2en`.

Every package pins its own sparse checkout of upstream with only the files it builds from, so an upstream commit rebuilds only what it touched.
Each takes upstream's latest release tag as its version, through `nix-update --version=branch`, since every crate stays at 0.1.0.
`mkKbuild.nix` pins a kernel series rather than `linuxPackages_latest`, since upstream's amdgpu patches break on newer kernels, so moving to the next series stays a deliberate step.
Every driver builds with the compiler of that series.
It follows the series of the Fedora release upstream targets, or the oldest one nixpkgs still ships once that one reached its end of life.
The bridge, USB host controller, audio, AVE and Sidecar drivers share one `apple-t2-bridge` Kbuild unit and symbol namespace.
Its early modules and the ALSA UCM and DSP packages follow upstream's renamed drivers.
The iMac Pro gets `pcie_ports=compat` for S3 resume, and all iMacs omit forced ASPM.
The amdgpu series includes upstream's 5K iMac Pro panel fixes, while its temporary GFX6-8 modifier workaround is skipped with Mesa 26.3 or newer, as upstream requests.
The module selects patched amdgpu for hybrid MacBook Pros and for the 5K panels of iMac20,1, iMac20,2 and iMacPro1,1 without selecting a boot GPU on the iMacs.
Mutter selects its primary GPU from the connected panel each boot, since firmware can route the panel to either GPU on hybrid MacBooks.
The packages install upstream's systemd units, patched with `--replace-fail`, and the modules load them through `systemd.packages` and set `wantedBy`, since NixOS ignores `[Install]`.
The Touch Bar renderer reads Adwaita, Inter, Cantarell and the Noto fallbacks directly from their Nix store paths.
`custom.apple-t2.power-indicator.enable` installs T2 Power Indicator, which users enable through the Extensions app independently of KaiT2en Vornehm.
`custom.apple-t2.touchbar.dfr-creator.enable` installs T2 DFR Creator, whose restart button restarts the user's panel unit, since the daemon runs as a system unit here.
Upstream relies on Fedora's firewalld zones, which allow any high port and open `nm-shared` to the hotspot, so `kait2en.airshare` listens for Quick Share on the fixed port 8771 instead of a random one, and its module opens that port and AirDrop's on `awdl0`.
It trusts the one-off hotspot interface `t2qs0` as a whole, which needs DHCP, DNS and another random port, and which only the phone handed its random WPA key over Bluetooth can join.

## Hardening

Everything upstream offers stays available, but each feature is an option of the module, and only the hardware's own drivers are always on.
`kait2en.modules` leaves out the drivers of disabled features through `excludedDrivers`, such as the Touch Bar display, the actuator, AVE and Sidecar, the Magic Mouse, MFi fast charging and APFS, so they can neither load nor be bound by a device.
`kait2en.wireless` only applies the AWDL patches with AirShare, and drops brcmfmac's debug messages unless `custom.apple-t2.wireless.debug` asks for them.
`mkPatchedDrivers` applies the patch series without fuzz, so a kernel bump that moves a hunk fails the build instead of landing it elsewhere.
A patch whose fuzzed hunks were reviewed names its fuzz in `fuzzedPatches`, which fails once the patch applies without.
Every service a package ships comes with its systemd sandbox as a drop-in, the strictest one unless the package relaxes it, see `sandbox.nix`.
The system units run in `kait2en.slice`, whose IP filter allows link-local and multicast addresses only, and which no unit in it can widen.
The user units cannot be filtered by address, so they only get the Unix and netlink sockets they need, except AirShare's receiver, which needs the shared network for Quick Share.
The D-Bus policies of AirShare's root helpers only admit the group `kait2en-airshare`, and Power Explorer's root helper asks for an admin password.
The T2's link is named `t2bridge`, and the firewall lets only root, which every daemon on it runs as, send over it.
The daemons that only write sysfs attributes run as dynamic users instead of root, with a group that udev opens exactly those attributes to.
The keyboard backlight daemon runs as a dynamic user in the `input` group, since UPower and logind serve any user.
System units without capabilities run in a user namespace, and those that open no sockets cannot create any.
The Touch Bar daemon runs as a system unit with the user's identity, so that it alone holds the group that reads the keyboard and types through uinput, which upstream's user unit puts the user in.
Touch ID makes its root daemon and bridgeOS part of authentication, since fprintd grants login and sudo on the match they report.
The IOMMU isolates the DMA of every internal device but the T2, which already sees the storage it encrypts, unless `custom.apple-t2.iommu.passthrough` restores upstream's global passthrough.
Without `custom.apple-t2.thunderbolt.enable`, the `thunderbolt` driver cannot load, so no device tunnels PCIe through the ports, while USB and DisplayPort alternate mode keep working.
The firmware comes from a macOS recovery image at build time, see `apple-t2-firmware`, so nothing mounts macOS at runtime.

## NixOS fork

[KaiT2en-NixOS](https://github.com/kaiT2en/KaiT2en-NixOS), the official NixOS fork, packages the same upstream with a patched kernel and hand-written units.
Its workarounds without an upstream counterpart are not carried over, such as the `cdc_ncm` rebind when the bridge link lacks carrier after boot, and the UCM and DSP rework leaving the DSP sink as the only speaker device.
The fork's ZFS hold-back and its switch to nixpkgs' APFS driver address its own patched kernel, while this module builds the vendored APFS driver against the stock nixpkgs kernel.
Host settings here select the hardware options directly, so the fork's model profiles are unnecessary.

## Licensing

Upstream's drivers are GPL-2.0, everything else is GPL-3.0-or-later with additional terms under section 7.
Its 7(b) keeps the author attribution, and its 7(c) asks modified versions to state that they are based on KAIT2EN.
Every package therefore installs upstream's notices to `share/licenses/<pname>`, with the component's own `LICENSE` where it has one, and a README stating that it is a modified version based on KAIT2EN.
The KAIT2EN logos and brand artwork are all rights reserved and derived works must remove them, so the GTK apps show their own icon in place of the wordmark.
`kait2en.journal` also vendors Apache-2.0 code, `kait2en.airshare` Apache-2.0 and BSD-style protobuf definitions, and `kait2en.touchbar` derives from the MIT-licensed tiny-dfr.

## Deliberately not packaged

- `t2-dgpu-control` and `t2-hybrid-gpu-control` are replaced by `custom.apple-t2.graphics.mode`.
- `t2-gpu-preboot` resets to the iGPU before POST after macOS chose the dGPU, `apple-t2-gpu` only catches up on the following boot. It chainloads Fedora's shim, needs nightly `-Z build-std` for its UEFI target, and moves its own entry to the front of `BootOrder` on every boot.
- `t2-force-click` is replaced by `trackpad.nix`.
- `t2-fan-control` and `t2-power-tune` change limits the firmware already manages.
- `t2-kernel-builder` needs a patched Fedora kernel.
- `kait2en-update` and the installer's `update-map` rerun upstream's installer from a git checkout.
- The KaiT2en Plymouth theme only brands the boot splash of Plymouth's `two-step` plugin.
- The optional KaiT2en GDM branding only brands the login screen, by rebuilding GNOME Shell's theme resource.
- KaiT2en Vornehm restyles GNOME, Firefox and Ptyxis for the invoking user, and its wallpapers carry no redistribution license.
- `kait2en-multicall` drives GRUB and upstream's installer, and its `boot-macos` is `systemctl reboot --boot-loader-entry=auto-osx` on systemd-boot.
- `t2-sidecar` streams through a Sunshine fork with V4L2 encoding until [LizardByte/Sunshine#5717](https://github.com/LizardByte/Sunshine/pull/5717) lands, `custom.apple-t2.ave.enable` builds the `t2-sidecar` encoder it needs.
- `install-macos-mount.sh` probes every APFS volume at boot, `custom.apple-t2.apfs.enable` builds the `apfs` driver, so `mount -t apfs -o ro,vol=<n>` or a `fileSystems` entry mounts one.
- `install-acpi-fixes.sh` needs the machine's own patched AML, check `journalctl -kb | grep -E 'AE_AML_BUFFER_LIMIT|Marking method.*_PDC'` first.
