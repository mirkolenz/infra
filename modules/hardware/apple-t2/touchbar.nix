# The Touch Bar, drawn by upstream's daemon instead of tiny-dfr. See
# `pkgs/by-name/kait2en/touchbar.nix`. The user service switches the panel to
# the display through a system unit its polkit rule allows, so the console and
# GDM keep Apple's firmware row, and the udev rules switch it again on resume.
# That unit pulls in the daemon, which runs as the user, but alone holds the
# group of the keyboard and uinput, so no other program of the user can log or
# type keystrokes.
{
  flake.modules.nixos.apple-t2 =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.custom.apple-t2.touchbar;
      inherit (config.custom.apple-t2) user;
      package = pkgs.kait2en.touchbar;
      settingsFormat = pkgs.formats.toml { };
      # Named by upstream's udev rules.
      group = "kait2en-touchbar";

      account = config.users.users.${user};
      # The user's runtime directory, with its session bus and PipeWire.
      runtimeDir = "/run/user/${toString account.uid}";
      session = "kait2en-touchbar-session@${toString account.uid}";
    in
    {
      options.custom.apple-t2.touchbar = {
        enable = lib.mkEnableOption "the Apple T2 Touch Bar daemon for {option}`custom.apple-t2.user`";

        dfr-creator.enable = lib.mkEnableOption "T2 DFR Creator, which makes the SVG icons of the personal keys";

        settings = lib.mkOption {
          inherit (settingsFormat) type;
          default = { };
          description = ''
            Overrides of the defaults in upstream's `config/touchbar.toml`.
            A personal `~/.config/kait2en-touchbar/config.toml` replaces them.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = user != null && account.uid != null;
            message = "custom.apple-t2.touchbar needs custom.apple-t2.user with a fixed uid";
          }
        ];

        # The CLI inspects and resets the learned timeouts.
        environment.systemPackages = [
          package
        ]
        ++ lib.optional cfg.dfr-creator.enable pkgs.kait2en.dfr-creator;
        environment.etc."kait2en/touchbar.toml" = lib.mkIf (cfg.settings != { }) {
          source = settingsFormat.generate "touchbar.toml" cfg.settings;
        };

        services.udev.packages = [ package ];
        services.upower.enable = true;
        systemd.packages = [ package ];
        users.groups = {
          ${group} = { };
          ${package.sysfsGroup} = { };
        };

        # Upstream's rule admits the group, which here holds the devices.
        security.polkit = {
          enable = true;
          extraConfig = ''
            polkit.addRule(function(action, subject) {
              if (action.id == "org.freedesktop.systemd1.manage-units" &&
                  subject.user == "${user}" &&
                  action.lookup("unit") == "${session}.service" &&
                  ["start", "stop"].indexOf(action.lookup("verb")) >= 0)
                return polkit.Result.YES;
            });
          '';
        };

        systemd.user.services.kait2en-touchbar-panel = {
          wantedBy = [ "graphical-session.target" ];
          unitConfig.ConditionUser = user;
        };

        systemd.services.${session} = {
          overrideStrategy = "asDropin";
          wants = [ "kait2en-touchbar.service" ];
        };

        systemd.services.kait2en-touchbar = {
          description = "T2 Touch Bar";
          requisite = [ "${session}.service" ];
          after = [ "${session}.service" ];
          partOf = [ "${session}.service" ];
          startLimitIntervalSec = 30;
          startLimitBurst = 5;
          environment = {
            XDG_RUNTIME_DIR = runtimeDir;
            DBUS_SESSION_BUS_ADDRESS = "unix:path=${runtimeDir}/bus";
          };
          # It draws to DRM, reads the digitizer and the keyboard's Fn key,
          # types through uinput, finds them through udev, and keeps its state
          # in the home. Upstream's rules open the backlight and haptics to
          # the group.
          serviceConfig = pkgs.kait2en.sandbox.settings "system" {
            ExecStart = lib.getExe package;
            Restart = "on-failure";
            RestartSec = 2;
            User = user;
            SupplementaryGroups = [ group ];
            PrivateNetwork = false;
            RestrictAddressFamilies = [ "AF_NETLINK" ];
            PrivateDevices = false;
            DeviceAllow = [
              "char-drm rw"
              "char-input rw"
              "/dev/uinput rw"
            ];
            ProtectHome = false;
            ReadWritePaths = [ account.home ];
            ProtectKernelTunables = false;
          };
        };
      };
    };
}
