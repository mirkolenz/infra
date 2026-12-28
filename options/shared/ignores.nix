# Disposable files and backup excludes, shared across nixos/darwin/home.
# Values are assigned in modules/core/ignores.nix.
{ lib, ... }:
let
  # restic expands variables in its patterns, use `?` to match a literal dollar sign
  patterns = lib.types.listOf (lib.types.strMatching "[^$]+");
in
{
  options.custom.ignores = lib.mkOption {
    type = patterns;
    description = ''
      Patterns of disposable files such as OS metadata and toolchain caches, which git and backups exclude.
      They have to be valid for both gitignore and restic.
    '';
  };

  options.custom.backupIgnores = lib.mkOption {
    type = patterns;
    description = ''
      Patterns that backups of the home directory exclude, the disposable files plus caches,
      all hidden files and directories directly in the home directory, and on macOS most of `~/Library`.
    '';
  };
}
