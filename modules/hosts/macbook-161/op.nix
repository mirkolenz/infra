# 1Password-backed secrets. Consumers reference the resolved paths through
# `config.services.onepassword-secrets.secretPaths.<name>`, so cleartext values
# never enter the nix store or the git repo.
# The restic unit orders after opnix through the template resticEnv.
{
  configurations.nixos.macbook-161.module = {
    services.onepassword-secrets.secrets = {
      resticRepository.reference = "op://NixOS/MacBook 161 Restic/repository";
      resticPassword.reference = "op://NixOS/MacBook 161 Restic/credential";
      resticAccessKeyId.reference = "op://NixOS/MacBook 161 Restic/access-key-id";
      resticSecretAccessKey.reference = "op://NixOS/MacBook 161 Restic/secret-access-key";
    };
  };
}
