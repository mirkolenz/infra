{ config, lib, ... }:
let
  backups = lib.filterAttrs (_: backup: backup.onepassword.enable) config.services.restic.backups;
  services = map (name: "restic-backups-${name}") (lib.attrNames backups);
in
{
  imports = [ ../shared/_restic.nix ];

  config = lib.mkIf (backups != { }) {
    services.onepassword-secrets.templates.resticAws = { inherit services; };
    # The nixpkgs wrapper also exports the service environment.
    systemd.services = lib.genAttrs services (_: {
      environment.AWS_SHARED_CREDENTIALS_FILE =
        config.services.onepassword-secrets.templatePaths.resticAws;
    });
  };
}
