# SMC power monitoring and the periodic full charge that recalibrates the gauge.
{
  flake.modules.nixos.apple-t2 =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      systemd.packages = [ pkgs.kait2en.smc-control ];
      systemd.services.t2-smc-gaugingd.wantedBy = [ "multi-user.target" ];

      environment.systemPackages = lib.optional config.services.desktopManager.gnome.enable pkgs.kait2en.power-indicator;
    };
}
