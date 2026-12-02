# Broadcom Wi-Fi across S3. See `pkgs/by-name/kait2en/suspend.nix`.
# The script only acts on the MacBookPro14,1, so other models leave it out,
# while a generic image keeps it like upstream.
{
  flake.modules.nixos.apple-t2 =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    lib.mkIf
      (lib.elem config.custom.apple-t2.model [
        null
        "MacBookPro14,1"
      ])
      {
        systemd.packages = [ pkgs.kait2en.suspend ];
        systemd.services.kait2en-suspend.wantedBy = [ "sleep.target" ];
      };
}
