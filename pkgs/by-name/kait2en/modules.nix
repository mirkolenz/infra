# Out-of-tree drivers for Macs with an Apple T2 security chip, shipped upstream
# as DKMS packages and built here against a stock nixpkgs kernel. Unlike the
# t2linux patch set they replace, nothing here rebuilds the kernel.
# https://github.com/kaiT2en/KaiT2en-Fedora/tree/main/modules
{
  lib,
  kait2en,
  # Drivers of `packages` or `aveMembers` to leave out, such as those of
  # features a host does not use. The rest of the stack builds without them.
  excludedDrivers ? [ ],
}:
let
  # Staged into the bridge Kbuild unit from AVE.
  aveMembers = [
    "t2-ave"
    "t2-sidecar"
  ];

  # One directory per DKMS package.
  packages = [
    "apple-t2-bridge"
    "t2smc"
    "t2bdrm"
    "t2touchbar"
    "hid_t2magicmouse"
    "t2_precision_trackpad"
    "t2_trackpad_actuator"
    "t2mfi_fastcharge"
    "t2gmux"
    "t2smp"
    "t2sbs"
    "linux-apfs-rw"
  ];

  # The keyboard sits behind the T2's virtual USB host controller, and t2smc
  # registers the SMC-backed clock that keeps the initrd off the epoch. t2sbs
  # follows it so the battery already has its charge limit when UPower first
  # probes it.
  earlyModules = [
    "apple-t2-bridge"
    "apple-t2-vhci-hcd"
    "t2hid"
    "t2smc"
    "t2sbs"
  ];

  # Each claims a device one of the packages above drives, and whichever binds
  # first wins.
  replacedModules = [
    "acpi_tad"
    "applesmc"
    "macsmc"
    "hid_apple"
    "hid_appletb_bl"
    "hid_appletb_kbd"
    "hid_magicmouse"
    "appletbdrm"
    "apple_bce"
    "apple_mfi_fastcharge"
    "apple_gmux"
    "sbs"
  ];

  kernelParams = [
    # The T2 bridge needs the IOMMU, audio and suspend need it passed through,
    # and `pm_async=off` serialises the resume ordering the T2 depends on.
    "intel_iommu=on"
    "iommu=pt"
    "pm_async=off"
    # Apple leaves ASPM disabled in firmware, the AMD dGPU included.
    "amdgpu.aspm=1"
    "pcie_aspm=force"
    "pcie_aspm.policy=powersave"
    # The firmware denies AER, which otherwise stalls resume for 20 seconds
    # before the EC interrupts come back.
    "pci=noaer"
    "i915.enable_guc=2"
    # S3, not s2idle: the T2 only reaches its low power state on the deep path,
    # and `t2smp` offlines the secondary CPUs so resume does not crawl.
    "mem_sleep_default=deep"
    # `blacklistedKernelModules` only suppresses loading by alias, which leaves
    # a module something asks for by name.
    "module_blacklist=${lib.concatStringsSep "," replacedModules}"
    # Stopped at their init functions, since Fedora builds them into the kernel
    # where no module blacklist reaches. nixpkgs builds them as modules, whose
    # init passes the same check.
    "initcall_blacklist=cmos_init,magicmouse_driver_init"
  ];

  # Upstream filters `ADD_ARGS` by the DMI product name after building it,
  # a null model keeps all of them like on an unknown machine. Without
  # `iommuPassthrough`, `apple-t2/kernel.nix` passes the T2 alone through.
  kernelParamsFor =
    { model, iommuPassthrough }:
    lib.subtractLists (
      # The Ethernet controllers of the iMacs do not survive forced ASPM.
      lib.optional (model != null && lib.hasPrefix "iMac" model) "pcie_aspm=force"
      ++ lib.optional (!iommuPassthrough) "iommu=pt"
    ) kernelParams
    # The iMac Pro hangs during SMP resume without compatibility mode.
    ++ lib.optional (model == "iMacPro1,1") "pcie_ports=compat";

  unknownDrivers = lib.subtractLists (packages ++ aveMembers) excludedDrivers;
  builtPackages = lib.subtractLists excludedDrivers packages;
  builtAveMembers = lib.subtractLists excludedDrivers aveMembers;

  # Each list above mirrors an array of an upstream installer script.
  mirrored = [
    {
      file = "scripts/fedora/install-dkms-modules.sh";
      array = "MODULES";
      values = packages;
    }
    {
      file = "scripts/fedora/rebuild-initramfs.sh";
      array = "EARLY_MODULES";
      values = earlyModules;
    }
    {
      file = "scripts/fedora/install-kernel-args.sh";
      array = "ADD_ARGS";
      values = kernelParams;
    }
  ];
in
assert lib.assertMsg (
  unknownDrivers == [ ]
) "kait2en-modules: unknown excludedDrivers ${toString unknownDrivers}";
kait2en.mkKbuild (finalAttrs: {
  pname = "kait2en-modules";

  version = "0.1.16-unstable-2026-11-29";

  src = kait2en.fetchSource {
    rev = "fd6338bd7c12eb5fdebe9b08bcaa035cca6f586d";
    hash = "sha256-ZEZbsgZpT1r5KUTSStaPgKeMp6QzPHPFNlSqxGECZqA=";
    paths =
      map (dir: "modules/${dir}/") (lib.remove "linux-apfs-rw" packages)
      ++ map (dir: "t2-services/t2-ave/kernel/${dir}/") aveMembers
      ++ [ "third-party/linux-apfs-rw/" ]
      ++ lib.catAttrs "file" mirrored;
  };

  # The drift check runs here rather than in a `checkPhase`, so a moved list
  # fails in a second instead of after every module has compiled.
  postPatch = ''
    ${kait2en.checkUpstreamArrays mirrored}
  ''
  # One Kbuild unit, so its members have to be staged into it. Built
  # separately they would each get their own symbol versions. The bridge's
  # Kbuild only descends into those present.
  + lib.optionalString (builtAveMembers != [ ]) ''
    cp -r ${
      lib.concatMapStringsSep " " (dir: "t2-services/t2-ave/kernel/${dir}") builtAveMembers
    } modules/apple-t2-bridge/

    # Fedora enables these through the Kconfig `select` of AVE and Sidecar,
    # which an out-of-tree build cannot apply, so stage only the ones the stock
    # kernel lacks.
    stageKernelModule() {
      local config=$1 source=$2 module
      module="''${source##*/}"

      if grep -q "^CONFIG_$config=[ym]$" ${finalAttrs.passthru.kernel.configfile}; then
        return
      fi

      # `--occurrence=1` stops at the match instead of scanning the whole tree.
      tar -xOf ${finalAttrs.passthru.kernel.src} --occurrence=1 \
        "linux-${finalAttrs.passthru.kernel.version}/$source" > "modules/apple-t2-bridge/$module"
      printf 'obj-m += %s\n' "''${module%.c}.o" >> modules/apple-t2-bridge/Kbuild
    }

    stageKernelModule V4L2_MEM2MEM_DEV drivers/media/v4l2-core/v4l2-mem2mem.c
    stageKernelModule VIDEOBUF2_VMALLOC drivers/media/common/videobuf2/videobuf2-vmalloc.c
  ''
  # Vendored outside `modules`, and its DKMS `PRE_BUILD` writes the header
  # with the version it reports.
  + lib.optionalString (lib.elem "linux-apfs-rw" builtPackages) ''
    cp -r third-party/linux-apfs-rw modules/
    (cd modules/linux-apfs-rw && sh genver.sh)
  '';

  # Kbuild directly, which is all the `all` targets of upstream's Makefiles do.
  drivers = map (package: "modules/${package}") builtPackages;

  # What the NixOS module needs, declared next to the upstream references.
  passthru = {
    inherit
      earlyModules
      kernelParamsFor
      replacedModules
      ;
  };

  meta = {
    description = "Out-of-tree kernel drivers for Macs with an Apple T2 security chip";
    # The drivers keep the SPDX header of the kernel file they forked, which is
    # GPL-2.0-only for some and GPL-2.0-or-later for others.
    # The vendored APFS driver is GPL-2.0-only with BSD-3-Clause decompressors.
    license = with lib.licenses; [
      gpl2Only
      gpl2Plus
      bsd3
    ];
  };
})
