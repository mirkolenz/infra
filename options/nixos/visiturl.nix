{
  lib,
  pkgs,
  config,
  ...
}:
let
  enabled = lib.filterAttrs (_: entry: entry.enable) config.custom.visiturl;
  units = lib.mapAttrs' (_: entry: lib.nameValuePair entry.name entry) enabled;
in
{
  options.custom.visiturl = lib.mkOption {
    default = { };
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, ... }:
        {
          options = {
            enable = lib.mkEnableOption "periodically visit a URL";
            name = lib.mkOption {
              type = lib.types.str;
              default = name;
            };
            description = lib.mkOption {
              type = lib.types.str;
              default = "";
            };
            url = lib.mkOption {
              type = lib.types.nullOr lib.types.singleLineStr;
              default = null;
              example = "https://example.com/health";
              description = "Public URL stored in the Nix store.";
            };
            urlFile = lib.mkOption {
              type = lib.types.nullOr lib.types.externalPath;
              default = null;
              example = "/etc/credstore/heartbeat.url";
              description = "File containing the complete URL, including any secret token.";
            };
            interval = lib.mkOption {
              type = lib.types.str;
            };
          };
        }
      )
    );
  };
  config = {
    assertions = lib.mapAttrsToList (name: entry: {
      assertion = (entry.url != null) != (entry.urlFile != null);
      message = "custom.visiturl.${name} requires exactly one of url or urlFile.";
    }) enabled;

    systemd.timers = lib.mapAttrs (_: entry: {
      wantedBy = [ "timers.target" ];
      inherit (entry) description;
      timerConfig = {
        OnBootSec = entry.interval;
        OnUnitActiveSec = entry.interval;
      };
    }) units;

    systemd.services = lib.mapAttrs (_: entry: {
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        DynamicUser = true;
        # Keep the URL out of the process list and the response out of the journal.
        LoadCredential = "url:${
          if entry.urlFile != null then entry.urlFile else pkgs.writeText "${entry.name}-url" entry.url
        }";
        ExecStart = "${lib.getExe pkgs.wget} --quiet --output-document=/dev/null --input-file=%d/url";
      };
    }) units;
  };
}
