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
      inherit (pkgs.kait2en) smc-control;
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
          services.udev.packages = [ smc-control ];
          systemd.packages = [ smc-control ];
          systemd.services.t2-smc-gaugingd.wantedBy = [ "multi-user.target" ];
          users.groups.${smc-control.sysfsGroup} = { };
        })

        (lib.mkIf cfg.power-indicator.enable {
          environment.systemPackages = [ pkgs.kait2en.power-indicator ];
        })
      ];
    };
}
