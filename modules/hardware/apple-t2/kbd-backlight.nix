# The keyboard backlight idle timeout, which upstream installs on every T2
# MacBook. See `pkgs/by-name/kait2en/kbd-backlight.nix`. It reads every input
# event, though only to time the idle, as a dynamic user in the `input` group.
{
  flake.modules.nixos.apple-t2 =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.custom.apple-t2;
    in
    {
      options.custom.apple-t2.kbd-backlight.enable =
        lib.mkEnableOption "the Apple T2 keyboard backlight idle timeout";

      config = lib.mkIf cfg.kbd-backlight.enable {
        services.upower.enable = true;
        systemd.packages = [ pkgs.kait2en.kbd-backlight ];
        systemd.services.t2-kbd-backlight.wantedBy = [ "multi-user.target" ];
      };
    };
}
