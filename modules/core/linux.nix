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

      documentation = {
        nixos.enable = false;
        # this is slow
        man.cache.enable = false;
      };

      hardware.enableAllFirmware = true;

      environment.systemPackages = with pkgs; [
        pciutils
        smartmontools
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
        dates = lib.mkDefault "04:00";
        allowReboot = true;
        runGarbageCollection = true;
        rebootWindow = {
          lower = lib.mkDefault "04:00";
          upper = lib.mkDefault "05:00";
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
