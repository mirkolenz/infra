{ lib', ... }:
{
  configurations.nixos.hetzner-cloud.module =
    { lib, ... }:
    {
      disko.devices.disk.main = {
        device = lib.mkDefault "/dev/sda";
        type = "disk";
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
                  "/root" = lib'.disk.btrfs "/";
                  "/home" = lib'.disk.btrfs "/home";
                  "/nix" = lib'.disk.btrfs "/nix";
                };
              };
            };
          };
        };
      };

      boot.loader.efi.efiSysMountPoint = "/boot";
    };
}
