# NixOS base profile: core system settings, base programs, auto-upgrade and the
# always-on/server tweaks (nixos.base), plus the full-system packages
# (nixos.default). Foundational config that is not a distinct feature domain.
{
  flake.modules.nixos.base =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      system.stateVersion = config.custom.stateVersions.linux;

      services.fwupd.enable = !config.boot.isContainer;

      # nothing uses bcache, so keep its tools and udev rules out of the system and initrd
      boot.bcache.enable = false;

      boot.tmp.cleanOnBoot = true;

      systemd.enableStrictShellChecks = true;

      # The coredump socket of systemd-coredumpd needs kernel 6.19, and upstream asks to disable the unit
      # where such a kernel is known to be unavailable. Otherwise it skips itself on every activation,
      # which fails the start job of systemd-coredump-register that it upholds and triggers `OnFailure=`.
      # Coredumps then use the per-crash `systemd-coredump@.service` of 50-coredump.conf.
      systemd.services.systemd-coredumpd.enable = lib.versionAtLeast config.boot.kernelPackages.kernel.version "6.19";

      documentation = {
        nixos.enable = false;
        # this is slow
        man.cache.enable = false;
      };

      hardware.enableAllFirmware = true;

      environment.variables.BROWSER = lib.mkIf (!config.custom.features.graphical.enable) "echo";

      environment.systemPackages = with pkgs; [
        pciutils
        usbutils
      ];

      programs = {
        # enabled by default, outside of `environment.defaultPackages`
        nano.enable = false;
        git.enable = true;
        neovim = {
          enable = true;
          viAlias = true;
          vimAlias = true;
        };
      };

      system.autoUpgrade = {
        flake = "github:mirkolenz/infra";
        upgrade = false;
        dates = "04:00";
        allowReboot = true;
        runGarbageCollection = true;
        rebootWindow = {
          lower = "04:00";
          upper = "05:00";
        };
        # only unattended on always-on hosts
        enable = lib.mkDefault config.custom.features.unattended.enable;
      };

      systemd.sleep.settings.Sleep = lib.mkIf config.custom.features.unattended.enable {
        AllowSuspend = lib.mkDefault "no";
        AllowHibernation = lib.mkDefault "no";
        AllowSuspendThenHibernate = lib.mkDefault "no";
        AllowHybridSleep = lib.mkDefault "no";
      };
    };

  flake.modules.nixos.default =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [
        strace
      ];
    };
}
