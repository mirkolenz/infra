# Unlock LUKS devices over SSH from the initrd through a USB Ethernet adapter.
# Log in with `ssh -p 2222 root@<host>`.
# https://wiki.nixos.org/wiki/Remote_disk_unlocking
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.initrdSsh;
  inherit (cfg) hostKey;
  hostKeyArg = lib.escapeShellArg hostKey;
in
{
  options.custom.initrdSsh = {
    enable = lib.mkEnableOption "unlocking LUKS devices over SSH from the initrd";
    hostKey = lib.mkOption {
      type = lib.types.externalPath;
      default = "/etc/ssh/initrd_ssh_host_ed25519_key";
      description = ''
        Dedicated host key created on first bootloader installation.
        Keep it separate from the system key because the initrd is unencrypted.
      '';
    };
  };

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
          # Its own port keeps the second host key apart in known_hosts.
          port = 2222;
          authorizedKeys = config.custom.user.sshKeys;
          # A string, so it becomes an initrd secret instead of landing in the store.
          hostKeys = [ hostKey ];
        };
      };
      # The generic DHCP network of nixpkgs needs `networking.useDHCP`,
      # which NetworkManager turns off.
      systemd.network.networks."99-ethernet" = {
        matchConfig = {
          Type = "ether";
          Kind = "!*";
        };
        DHCP = "yes";
      };
      systemd.users.root.shell = "/bin/systemd-tty-ask-password-agent";
    };

    # The only hook before the bootloader install, which appends the key to the initrd.
    # Only the actions installing the bootloader need it.
    system.preSwitchChecks.initrdSshHostKey = ''
      if [[ ( $2 == switch || $2 == boot ) && ! -s ${hostKeyArg} ]]; then
        ${lib.getExe' pkgs.coreutils "mkdir"} -p ${lib.escapeShellArg (lib.dirOf hostKey)}
        # An empty key left by an interrupted run would make ssh-keygen prompt for overwriting.
        ${lib.getExe' pkgs.coreutils "rm"} -f ${hostKeyArg}
        ${lib.getExe' config.programs.ssh.package "ssh-keygen"} -q -t ed25519 -N "" -C "" -f ${hostKeyArg}
      fi
    '';
  };
}
