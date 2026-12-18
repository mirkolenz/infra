# Push notifications via ntfy. The template `notify@<unit>.service` publishes the last log lines
# of the unit in the current boot, and a top-level drop-in adds it as `OnFailure=` to every system service.
{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.custom.notify;
in
{
  options.custom.notify = {
    enable = lib.mkEnableOption "push notifications about failed services";
    server = mkOption {
      type = types.str;
      example = "https://ntfy.example.com";
      description = "Base URL of the ntfy server, which has to allow anonymous publishing to the topic.";
    };
    topic = mkOption {
      type = types.str;
      description = "Topic the notifications are published to.";
    };
  };

  config = lib.mkIf cfg.enable {
    # The unit builder merges the drop-in directories of packages, but not those of `systemd.units`,
    # so a package provides the top-level drop-in, which other modules may extend.
    systemd.packages = [
      (pkgs.writeTextDir "etc/systemd/system/service.d/notify.conf" (
        utils.systemdUtils.lib.settingsToSections {
          Unit.OnFailure = "notify@%n.service";
        }
      ))
    ];

    # Masks the top-level drop-in, so a failed notification does not trigger another one.
    systemd.units."notify@.service.d/notify.conf".enable = false;

    systemd.services."notify@" = {
      description = "Push notification about %i";
      # Only ordered, since requiring `sysinit.target` would start the failed units of the early boot again,
      # whose failures would trigger this unit in an endless loop.
      # The retries below cover a network that is not online yet.
      after = [ "basic.target" ];
      before = [ "shutdown.target" ];
      conflicts = [ "shutdown.target" ];
      path = [
        config.systemd.package
        pkgs.jq
        pkgs.curl
      ];
      scriptArgs = "%i";
      # The unit and boot matches use the journal index, so the lookup stays cheap,
      # and they include the messages of PID 1, which explain failed jobs of units that never ran.
      # jq truncates by code points, ntfy turns messages above 4K into attachments.
      # The retries back off exponentially for about 4 minutes,
      # and each attempt times out, so a blackholed tailnet address while away cannot stall them.
      script = ''
        unit=$1
        journalctl --unit="$unit" --boot --lines=10 --output=cat --no-pager --quiet |
          jq --raw-input --slurp \
            --arg topic ${lib.escapeShellArg cfg.topic} \
            --arg title "$unit failed on ${config.networking.hostName}" \
            '{
              topic: $topic,
              title: $title,
              message: .[-3000:],
              priority: 4,
              tags: ["rotating_light"]
            }' |
          curl --fail-with-body --silent --show-error \
            --max-time 10 --retry 8 --retry-all-errors \
            --json @- ${lib.escapeShellArg cfg.server}
      '';
      # A failed instance would keep the failed unit loaded through `OnFailure=`,
      # which blocks a transient unit of the same name, such as of nixos-rebuild.
      unitConfig = {
        CollectMode = "inactive-or-failed";
        DefaultDependencies = false;
      };
      serviceConfig = {
        Type = "oneshot";
        # An unreachable server, such as outside of the LAN and the tailnet, only skips the notification.
        # These are the curl exit codes for unresolved hosts, refused connections, and timeouts,
        # while server errors such as a rejected topic still fail.
        SuccessExitStatus = [
          6
          7
          28
        ];
        DynamicUser = true;
        SupplementaryGroups = [ "systemd-journal" ];
      };
    };
  };
}
