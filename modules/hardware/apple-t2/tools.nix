# Upstream's diagnostic apps: bridgeOS processes and logs, the power state of
# every device, and the SMC sensors. Power Explorer and SMC Control run their
# privileged helpers through pkexec, the former without asking for a password.
{
  flake.modules.nixos.apple-t2 =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      options.custom.apple-t2.tools.enable =
        lib.mkEnableOption "the T2 Debug, T2 Power Explorer and T2 SMC Control apps";

      config = lib.mkIf config.custom.apple-t2.tools.enable {
        environment.systemPackages = with pkgs.kait2en; [
          debug
          power-explorer
          smc-control
        ];

        security.polkit.enablePkexecWrapper = true;
      };
    };
}
