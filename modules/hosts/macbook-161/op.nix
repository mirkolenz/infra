# 1Password-backed secrets. Consumers reference the resolved paths through
# `config.services.onepassword-secrets.secretPaths.<name>`, so cleartext values
# never enter the nix store or the git repo.
{
  configurations.nixos.macbook-161.module = {
    services.onepassword-secrets.secrets = {

      resticRepository = {
        reference = "op://NixOS/MacBook 161 Restic/repository";
        services = [ "restic-backups-offsite" ];
      };

      resticPassword = {
        reference = "op://NixOS/MacBook 161 Restic/credential";
        services = [ "restic-backups-offsite" ];
      };

      resticEnv = {
        reference = "op://NixOS/MacBook 161 Restic/env";
        services = [ "restic-backups-offsite" ];
      };

    };
  };
}
