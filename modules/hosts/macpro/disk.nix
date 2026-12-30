{ lib', ... }:
{
  configurations.nixos.macpro.module = {
    # The Raspberry Pi unlocks the disk at boot, see Tang Unlocking in the README.
    custom.initrdSsh.enable = true;
    boot.initrd.clevisLuksAskpass = {
      enable = true;
      useTang = true;
    };

    # The Adiantum cipher of the disk, replaces the default list without it.
    boot.initrd.luks.cryptoModules = [
      "adiantum"
      "aes"
      "algif_skcipher"
      "chacha"
      "nhpoly1305-sse2"
    ];

    # The backup disk is missing here on purpose, since disko erases every disk it knows.
    disko.devices.disk.main = {
      type = "disk";
      device = "/dev/disk/by-id/ata-Samsung_SSD_870_EVO_500GB_S6PYNM0W214632L";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = lib'.disk.espMountOptions;
            };
          };
          luks = {
            size = "100%";
            content = {
              type = "luks";
              name = "cryptroot";
              # The CPU has no AES instructions, so use the cipher made for that case.
              extraFormatArgs = [
                "--sector-size=4096"
                "--cipher=xchacha20,aes-adiantum-plain64"
                "--key-size=256"
              ];
              settings.allowDiscards = true;
              content = {
                type = "btrfs";
                extraArgs = [ "-f" ];
                subvolumes = {
                  "/root" = lib'.disk.btrfs "/";
                  "/home" = lib'.disk.btrfs "/home";
                  "/nix" = lib'.disk.btrfs "/nix";
                  # Large data whose old state is worthless, kept out of the snapshots of the root.
                  "/containers" = lib'.disk.btrfs "/var/lib/containers";
                  "/libvirt" = lib'.disk.btrfs "/var/lib/libvirt/images";
                };
              };
            };
          };
        };
      };
    };

    boot.loader.efi.efiSysMountPoint = "/boot";
  };
}
