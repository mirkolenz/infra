{ lib', ... }:
{
  configurations.nixos.macbook-131.module = {
    custom.networkUnlock.enable = true;

    disko.devices.disk.main = {
      type = "disk";
      device = "/dev/disk/by-id/nvme-APPLE_SSD_AP0256J_C08644301FFGXR4A0_1";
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
              extraFormatArgs = [ "--sector-size=4096" ];
              # Skipping dm-crypt's workqueues cut its write latency to that of the SSD,
              # it had averaged 20 ms against below 1 ms on the NVMe device itself.
              settings = {
                allowDiscards = true;
                bypassWorkqueues = true;
              };
              content = {
                type = "btrfs";
                extraArgs = [ "-f" ];
                subvolumes = {
                  "/root" = lib'.disk.btrfsLowEnd "/";
                  "/home" = lib'.disk.btrfsLowEnd "/home";
                  "/nix" = lib'.disk.btrfsLowEnd "/nix";
                  "/swap" = {
                    mountpoint = "/swap";
                    mountOptions = [ "noatime" ];
                  };
                };
              };
            };
          };
        };
      };
    };

    # Managed by NixOS instead of disko so that changing `size` recreates the file.
    swapDevices = [
      {
        device = "/swap/swapfile";
        size = 8 * 1024;
      }
    ];

    boot.loader.efi.efiSysMountPoint = "/boot";
  };
}
