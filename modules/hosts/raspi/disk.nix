# Flashed as image, see the README, and grown to the card size on first boot.
{ lib', ... }:
{
  configurations.nixos.raspi.module =
    { lib, pkgs, ... }:
    {
      disko.devices.disk.main = {
        type = "disk";
        device = lib.mkDefault "/dev/mmcblk0";
        imageSize = "8G";
        content = {
          type = "gpt";
          partitions = {
            # The firmware loads itself, U-Boot and config.txt from the first FAT partition,
            # U-Boot then starts systemd-boot from the same one, which only accepts an ESP.
            firmware = {
              size = "1G";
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

      disko.imageBuilder = {
        extraRootModules = [ "btrfs" ];
        extraPostVM = ''
          ${lib.getExe pkgs.zstd} --rm -T0 "$out"/*.raw
        '';
      };

      boot.growPartition = true;
      fileSystems."/".autoResize = true;

      # Managed by NixOS instead of disko so that changing `size` recreates the file.
      swapDevices = [
        {
          device = "/swap/swapfile";
          size = 8 * 1024;
        }
      ];

      # The swapfile does not fit into the image, so it is created after the root is grown.
      systemd.services.mkswap-swap-swapfile.after = [ "systemd-growfs-root.service" ];
    };
}
