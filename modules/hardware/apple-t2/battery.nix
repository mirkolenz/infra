# The periodic full charge that recalibrates the battery gauge, and the GNOME
# indicator of the power the SMC measures.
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
      options.custom.apple-t2 = {
        battery.enable = lib.mkEnableOption "the periodic full charge that recalibrates the battery gauge";

        power-indicator.enable = lib.mkEnableOption ''
          the GNOME Shell indicator of the power the SMC measures, which users
          enable through the Extensions app
        '';
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.battery.enable {
          systemd.packages = [ pkgs.kait2en.smc-control ];
          systemd.services.t2-smc-gaugingd.wantedBy = [ "multi-user.target" ];
        })

        (lib.mkIf cfg.power-indicator.enable {
          environment.systemPackages = [ pkgs.kait2en.power-indicator ];
        })
      ];
    };
}
