# Unlock LUKS devices over Ethernet from the initrd, through the Tang server of the Raspberry Pi or SSH.
# For Tang, bind the disks with `tangctl`, see Tang Unlocking in the README.
# For SSH, log in with `ssh-once -p 2222 root@<host>`, since the host key is new on every boot.
# https://wiki.nixos.org/wiki/Remote_disk_unlocking
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.networkUnlock;
  ssh-keygen = lib.getExe' config.programs.ssh.package "ssh-keygen";
in
{
  options.custom.networkUnlock.enable = lib.mkEnableOption "unlocking LUKS devices via Tang or SSH from the initrd";

  config = lib.mkIf cfg.enable {
    custom.commands.tangctl = {
      runtimeInputs = [
        pkgs.clevis
        pkgs.cryptsetup
        pkgs.jq
      ];
      text = /* bash */ ''
        # @describe Manage the Tang server that unlocks the disks of this machine at boot

        ${lib.toShellVar "disks" (lib.catAttrs "device" (lib.attrValues config.boot.initrd.luks.devices))}

        slots() {
          cryptsetup luksDump --dump-json-metadata "$1" | jq --raw-output '.tokens[] | select(.type == "clevis") | .keyslots[]'
        }

        # @cmd Show the server of each disk
        list() {
          for disk in "''${disks[@]}"; do
            echo "$disk"
            clevis luks list -d "$disk"
          done
        }

        # @cmd Bind the disks to a server, which replaces the previous one
        # @arg address!  IP address of the server, stored in the LUKS headers
        bind() {
          for disk in "''${disks[@]}"; do
            echo "$disk"
            old=$(slots "$disk")
            # unlike `clevis luks edit` and `regen`, this asks whether to trust the key of the server
            clevis luks bind -d "$disk" tang "$(jq --null-input --compact-output --arg url "http://$argc_address:7654" '{$url}')"

            for slot in $old; do
              clevis luks unbind -f -d "$disk" -s "$slot"
            done
          done
        }

        # @cmd Remove the server from the disks, the passphrase stays
        unbind() {
          for disk in "''${disks[@]}"; do
            echo "$disk"

            for slot in $(slots "$disk"); do
              clevis luks unbind -d "$disk" -s "$slot"
            done
          done
        }
      '';
    };

    boot.initrd = {
      clevisLuksAskpass = {
        enable = true;
        useTang = true;
      };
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
