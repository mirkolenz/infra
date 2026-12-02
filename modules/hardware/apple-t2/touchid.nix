# Touch ID through a stock fingerprint stack, nothing patched. See
# `pkgs/by-name/kait2en/touchid.nix`. `bridge.nix` installs its units, which
# include the drop-in tying fprintd to the bridge.
# `security.pam.services.*.fprintAuth` follows `services.fprintd.enable`, so
# login and sudo pick it up on their own.
{
  flake.modules.nixos.apple-t2 =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      package = pkgs.kait2en.touchid;
    in
    {
      options.custom.apple-t2.touchid.enable = lib.mkEnableOption ''
        the Apple T2 Touch ID sensor for login and sudo, which trusts its root
        daemon and bridgeOS to authenticate users
      '';

      config = lib.mkIf config.custom.apple-t2.touchid.enable {
        services.fprintd.enable = true;
        services.dbus.packages = [ package ];

        # Upstream's installer binds the fingers to the user running it.
        environment.etc."kait2en/t2-touchid.conf".source = pkgs.substitute {
          src = "${package}/etc/kait2en/t2-touchid.conf";
          substitutions = [
            "--replace-fail"
            "T2_TOUCHID_BIND_USER=none"
            "T2_TOUCHID_BIND_USER=${lib.defaultTo "none" config.custom.apple-t2.user}"
          ];
        };
      };
    };
}
