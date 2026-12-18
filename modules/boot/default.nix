# Boot defaults shared by all hosts, which enable their loader and set its stateful
# paths (`efiSysMountPoint`, `pkiBundle`) explicitly. See the README for Secure Boot.
{
  flake.modules.nixos.base =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.boot.lanzaboote;
    in
    {
      boot.binfmt.preferStaticEmulators = true;

      boot.loader = {
        generic-extlinux-compatible.configurationLimit = lib.mkDefault 10;
        grub.configurationLimit = lib.mkDefault 10;
        systemd-boot.configurationLimit = lib.mkDefault 10;
        systemd-boot.editor = false;
        systemd-boot.bootCounting = {
          enable = lib.mkDefault true;
          # A single power loss during the first boot must not discard a good generation.
          tries = lib.mkDefault 2;
        };
        efi.canTouchEfiVariables = lib.mkDefault true;
      };

      # Only a generation still on trial pulls in this target, so a good one never reboots on its own.
      # A hung boot would otherwise wait for a power cycle instead of using up its tries.
      systemd.targets.boot-complete.unitConfig = lib.mkIf config.custom.features.unattended.enable {
        JobTimeoutSec = "5min";
        JobTimeoutAction = "reboot-force";
      };

      boot.lanzaboote = {
        # https://nix-community.github.io/lanzaboote/explanation/automatic-provisioning.html
        autoGenerateKeys.enable = lib.mkDefault true;
        autoEnrollKeys = {
          enable = lib.mkDefault true;
          autoReboot = lib.mkDefault true;
        };
        # https://nix-community.github.io/lanzaboote/how-to-guides/enable-measured-boot.html
        measuredBoot.pcrs = lib.mkDefault [
          0
          4
          7
        ];
        # systemd-pcrlock allows 8 variants per PCR, 2 boot loaders x 4 generations.
        configurationLimit = lib.mkIf cfg.measuredBoot.enable (lib.mkDefault 4);
        # lanzaboote replaces systemd-boot but not its boot counting options
        bootCounting.initialTries = lib.mkIf config.boot.loader.systemd-boot.bootCounting.enable (
          lib.mkDefault config.boot.loader.systemd-boot.bootCounting.tries
        );
      };

      environment.systemPackages = lib.mkIf cfg.enable [ pkgs.sbctl ];
    };
}
