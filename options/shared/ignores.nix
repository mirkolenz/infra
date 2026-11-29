# Disposable files and backup excludes, shared across nixos/darwin/home.
# Values are assigned in modules/core/ignores.nix.
{ lib, ... }:
{
  options.custom.ignores = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    description = ''
      Patterns of disposable files such as OS metadata and toolchain caches, which git and backups exclude.
      They have to be valid for both gitignore and restic.
    '';
  };

  options.custom.backupIgnores = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    description = "Patterns that backups of the home directory exclude, the disposable files plus the caches and trash of the platform.";
  };
}
