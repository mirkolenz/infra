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
      inherit (config.services) openssh;
      sshUnit = if openssh.startWhenNeeded then "sshd.socket" else "sshd.service";
    in
    {
      boot.binfmt.preferStaticEmulators = true;

      boot.loader = {
        # Hold Space during startup to select another generation.
        timeout = lib.mkDefault 0;
        generic-extlinux-compatible.configurationLimit = lib.mkDefault 10;
        grub.configurationLimit = lib.mkDefault 10;
        systemd-boot = {
          configurationLimit = lib.mkDefault 10;
          editor = false;
          bootCounting = {
            enable = lib.mkDefault true;
            # A single power loss during the first boot must not discard a good generation.
            tries = lib.mkDefault 2;
          };
        };
        efi.canTouchEfiVariables = lib.mkDefault true;
      };

      # Only trial boots pull in boot-complete.target through systemd-bless-boot.
      systemd = lib.mkIf config.custom.features.unattended.enable {
        targets.boot-complete.unitConfig = {
          JobTimeoutSec = "5min";
          JobTimeoutAction = "reboot-force";
        };

        services.boot-check-sshd = lib.mkIf openssh.enable {
          description = "Check SSH before accepting a new generation";
          requiredBy = [ "boot-complete.target" ];
          before = [ "boot-complete.target" ];
          after = [ sshUnit ];
          restartIfChanged = false;
          unitConfig.FailureAction = "reboot";
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${config.systemd.package}/bin/systemctl is-active ${sshUnit}";
          };
        };
      };

      boot.lanzaboote = {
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
