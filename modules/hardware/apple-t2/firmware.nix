# Wi-Fi and Bluetooth firmware for the Broadcom chips of T2 Macs. See
# `pkgs/by-name/apple-t2-firmware.nix`.
{
  flake.modules.nixos.apple-t2 =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      options.custom.apple-t2.firmware.enable = lib.mkEnableOption ''
        the Wi-Fi and Bluetooth firmware, taken from a macOS recovery image at
        build time, which needs `allowUnfree`
      '';

      config = lib.mkIf config.custom.apple-t2.firmware.enable {
        hardware.firmware = [ pkgs.apple-t2-firmware ];
        # Only this host may build the firmware, see its package.
        nix.settings.extra-system-features = pkgs.apple-t2-firmware.requiredSystemFeatures;
      };
    };
}
