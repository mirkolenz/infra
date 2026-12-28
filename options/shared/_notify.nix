# Push notifications via ntfy, shared by the NixOS and nix-darwin modules that publish the failures.
{
  config,
  lib,
  pkgs,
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
    publish = mkOption {
      type = types.package;
      readOnly = true;
      description = "Command that publishes the failure of the service in its argument with the log from its input.";
      # jq truncates by code points, ntfy turns messages above 4K into attachments.
      # The retries back off exponentially for about 4 minutes,
      # and each attempt times out, so a blackholed tailnet address while away cannot stall them.
      default = pkgs.writeShellApplication {
        name = "notify-publish";
        runtimeInputs = [
          pkgs.jq
          pkgs.curl
        ];
        text = ''
          jq --raw-input --slurp \
            --arg topic ${lib.escapeShellArg cfg.topic} \
            --arg title "$1 failed on ${config.networking.hostName}" \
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
      };
    };
  };
}
