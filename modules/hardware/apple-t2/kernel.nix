# The out-of-tree drivers and the patched in-tree ones. Those only a feature
# uses are left out of the build without it, so they cannot load either.
{
  flake.modules.nixos.apple-t2 =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.custom.apple-t2;

      # The drivers of `kait2en.modules` that only serve a feature.
      featureDrivers = {
        t2bdrm = cfg.touchbar.enable;
        # The force click and the Touch Bar's haptic feedback, plain clicks
        # come from the trackpad itself.
        t2_trackpad_actuator = cfg.touchbar.enable || cfg.trackpad.forceClick.enable;
        hid_t2magicmouse = cfg.magicmouse.enable;
        t2mfi_fastcharge = cfg.fastcharge.enable;
        linux-apfs-rw = cfg.apfs.enable;
        t2-ave = cfg.ave.enable;
        t2-sidecar = cfg.ave.enable;
      };

      # nix build .#.packages.x86_64-linux.kait2en-modules
      drivers = pkgs.kait2en.modules.override {
        excludedDrivers = lib.attrNames (lib.filterAttrs (_: enable: !enable) featureDrivers);
      };

      wireless = pkgs.kait2en.wireless.override {
        awdl = cfg.airshare.enable;
        inherit (cfg.wireless) debug;
      };
    in
    {
      options.custom.apple-t2 = {
        magicmouse.enable = lib.mkEnableOption "the driver for external Magic Mice and Magic Trackpads";

        fastcharge.enable = lib.mkEnableOption "fast charging of iPhones and iPads over USB";

        apfs.enable = lib.mkEnableOption ''
          the APFS driver, which mounts a macOS volume with
          `mount -t apfs -o ro,vol=<n>`
        '';

        thunderbolt.enable =
          lib.mkEnableOption ''
            Thunderbolt, with upstream's runtime power management for its
            controller. Without it, no device can tunnel PCIe through the ports,
            while USB and DisplayPort alternate mode work on their own
          ''
          // {
            default = true;
          };

        iommu.passthrough = lib.mkEnableOption ''
          IOMMU passthrough for every internal device, as upstream sets for
          audio and suspend. Without it only the T2 gets it, while the IOMMU
          isolates the DMA of the others, such as the Wi-Fi and Bluetooth
          chips that run firmware on radio input
        '';

        wireless.debug = lib.mkEnableOption "the debug messages of brcmfmac, which upstream keeps";
      };

      config = lib.mkMerge [
        {
          # A stock cached kernel, taken back out of the package so the two
          # cannot drift apart.
          boot.kernelPackages = drivers.linuxPackages;

          # On every T2 Mac, though only those with an Intel GPU load i915, and
          # the thunderbolt patches only act on Titan Ridge and Ice Lake controllers.
          boot.extraModulePackages = [
            drivers
            wireless
            pkgs.kait2en.i915
          ]
          ++ lib.optional cfg.thunderbolt.enable pkgs.kait2en.thunderbolt;

          # Loaded by udev rather than forced like upstream, so the rule below
          # runs before the bridge binds.
          boot.initrd.availableKernelModules = drivers.earlyModules;

          boot.blacklistedKernelModules = drivers.replacedModules;

          # Declared and checked against upstream in `kait2en/modules.nix`.
          boot.kernelParams = drivers.kernelParamsFor {
            inherit (cfg) model;
            iommuPassthrough = cfg.iommu.passthrough;
          };
        }

        # The T2 already sees the storage it encrypts, and its functions get
        # an identity domain before their drivers bind, which is when the
        # kernel lets a group change it.
        (lib.mkIf (!cfg.iommu.passthrough) {
          boot.initrd.services.udev.rules = ''
            ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x106b", ATTR{iommu_group/type}="identity"
          '';
        })

        # A blacklist only stops loading by alias, this also stops loading by
        # name and as a dependency of `thunderbolt_net`.
        (lib.mkIf (!cfg.thunderbolt.enable) {
          boot.extraModprobeConfig = ''
            install thunderbolt ${lib.getExe' pkgs.coreutils "false"}
          '';
        })
      ];
    };
}
