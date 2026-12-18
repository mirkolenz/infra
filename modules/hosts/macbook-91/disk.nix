{ lib', ... }:
{
  configurations.nixos.macbook-91.module = {
    disko.devices.disk.main = {
      type = "disk";
      device = "/dev/disk/by-id/ata-SAMSUNG_SSD_830_Series_S0VZNEAC602106";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            size = "512M";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = lib'.disk.espMountOptions;
            };
          };
          root = {
            size = "100%";
            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];
              subvolumes = {
                "/root" = lib'.disk.btrfsLowEnd "/";
                "/home" = lib'.disk.btrfsLowEnd "/home";
                "/nix" = lib'.disk.btrfsLowEnd "/nix";
              };
            };
          };
        };
      };
    };

    boot.loader.efi.efiSysMountPoint = "/boot";

    swapDevices = [
      {
        device = "/swapfile";
        size = 4 * 1024;
      }
    ];
  };
}
