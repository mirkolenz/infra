# Unlock LUKS devices over SSH from the initrd through a USB Ethernet adapter.
# Log in with `ssh-once -p 2222 root@<host>`, since the host key is new on every boot.
# https://wiki.nixos.org/wiki/Remote_disk_unlocking
{
  config,
  lib,
  ...
}:
let
  cfg = config.custom.initrdSsh;
  ssh-keygen = lib.getExe' config.programs.ssh.package "ssh-keygen";
in
{
  options.custom.initrdSsh.enable = lib.mkEnableOption "unlocking LUKS devices over SSH from the initrd";

  config = lib.mkIf cfg.enable {
    boot.initrd = {
      # udev loads only the drivers matching present hardware.
      # Kconfig files of the candidates: https://github.com/torvalds/linux/tree/master/drivers/net
      availableKernelModules = [
        # USB adapters: Realtek, ASIX, Aquantia and class-compliant ones
        "r8152"
        "asix"
        "ax88179_178a"
        "aqc111"
        "cdc_ether"
        "cdc_ncm"
        # built-in ports: Intel, Realtek, Broadcom, Aquantia and Qualcomm Atheros
        "e1000e"
        "igb"
        "igc"
        "r8169"
        "tg3"
        "atlantic"
        "alx"
      ];
      network = {
        enable = true;
        # Hands NetworkManager unconfigured interfaces.
        flushBeforeStage2 = true;
        ssh = {
          enable = true;
          # Its own port keeps the changing host key apart from the one of the running system.
          port = 2222;
          authorizedKeys = config.custom.user.sshKeys;
          ignoreEmptyHostKeys = true;
        };
      };
      systemd = {
        network = {
          # The generic DHCP network of nixpkgs needs `networking.useDHCP`,
          # which NetworkManager turns off.
          networks."99-ethernet" = {
            matchConfig = {
              Type = "ether";
              Kind = "!*";
            };
            DHCP = "yes";
          };
          # A second port without a cable would otherwise delay services that wait for the network.
          wait-online.anyInterface = true;
        };
        users.root.shell = "/bin/systemd-tty-ask-password-agent";
        storePaths = [ ssh-keygen ];
        # Creates the missing host keys at their default paths, which only exist in memory until stage 2.
        # Stored ones would be readable on the unencrypted boot partition.
        services.sshd.preStart = "${ssh-keygen} -A";
      };
    };
  };
}
