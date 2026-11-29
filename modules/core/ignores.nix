# Disposable files and backup excludes, shared across nixos/darwin/home.
# The option declarations live in options/shared/ignores.nix.
let
  ignores = [
    # nix
    ".devenv"
    ".direnv"
    # dependencies and caches of the toolchains
    "node_modules/"
    ".venv/"
    "__pycache__/"
    # https://github.com/github/gitignore/blob/main/Global/macOS.gitignore
    ".DS_Store"
    ".AppleDouble"
    ".LSOverride"
    "Icon[\r]"
    "._*"
    ".DocumentRevisions-V100"
    ".fseventsd"
    ".Spotlight-V100"
    ".TemporaryItems"
    ".Trashes"
    ".VolumeIcon.icns"
    ".com.apple.timemachine.donotpresent"
    ".AppleDB"
    ".AppleDesktop"
    "Network Trash Folder"
    "Temporary Items"
    ".apdisk"
    # linux
    "*~"
    ".fuse_hidden*"
    ".directory"
    ".Trash-*"
    ".nfs*"
    "nohup.out"
    # https://github.com/github/gitignore/blob/main/Global/Windows.gitignore
    "Thumbs.db"
    "Thumbs.db:encryptable"
    "ehthumbs.db"
    "ehthumbs_vista.db"
    "*.stackdump"
    "[Dd]esktop.ini"
    "$RECYCLE.BIN/"
    "*.cab"
    "*.msi"
    "*.msix"
    "*.msm"
    "*.msp"
    "*.lnk"
  ];
  backupIgnores = ignores ++ [ ".cache" ];
in
{
  flake.modules.nixos.base.custom = {
    inherit ignores;
    backupIgnores = backupIgnores ++ [ ".local/share/Trash" ];
  };
  flake.modules.darwin.base.custom = {
    inherit ignores;
    backupIgnores = backupIgnores ++ [
      ".Trash"
      ".orbstack"
      "OrbStack"
      "Library/Application Support"
      "Library/Caches"
      "Library/CloudStorage"
      "Library/Developer/CoreSimulator"
      "Library/Developer/Xcode/DerivedData"
    ];
  };
  flake.modules.homeManager.default.custom = { inherit ignores; };
}
