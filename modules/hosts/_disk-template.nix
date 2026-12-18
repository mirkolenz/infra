# https://github.com/nix-community/disko/blob/master/example/luks-btrfs-subvolumes.nix
# https://github.com/nix-community/disko/blob/master/example/btrfs-subvolumes.nix
{ lib', ... }:
{
  custom.initrdSsh.enable = true;

  disko.devices.disk.main = {
    type = "disk";
    device = "PATH";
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
            settings = {
              allowDiscards = true;
              bypassWorkqueues = true;
            };
            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];
              subvolumes = {
                "/root" = lib'.disk.btrfs "/";
                "/home" = lib'.disk.btrfs "/home";
                "/nix" = lib'.disk.btrfs "/nix";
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
}
