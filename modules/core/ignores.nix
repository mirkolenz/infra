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
    "?RECYCLE.BIN/"
    "*.cab"
    "*.msi"
    "*.msix"
    "*.msm"
    "*.msp"
    "*.lnk"
  ];

  # Caches without a `CACHEDIR.TAG`, the tagged ones of cargo, pytest, ruff and uv need `--exclude-caches`.
  # These match at any depth, such as in projects.
  caches = [
    ".cache"
    ".gradle"
    ".astro/"
    ".build/"
    ".hypothesis/"
    ".ipynb_checkpoints/"
    ".next/"
    ".turbo/"
  ];

  # Anchored to the home directory, so the same names elsewhere stay in the backup.
  mkBackupIgnores =
    { home, ... }:
    platformPaths:
    ignores
    ++ caches
    ++ map (path: "${home.homeDirectory}/${path}") (
      [
        # tool state and caches, the configuration comes from this repo
        ".*"
        "go/pkg/mod"
      ]
      ++ platformPaths
    );
in
{
  flake.modules.nixos.base =
    { config, ... }:
    {
      custom = {
        inherit ignores;
        backupIgnores = mkBackupIgnores config.home-manager.users.${config.custom.user.login} [ ];
      };
    };
  flake.modules.darwin.base =
    { config, ... }:
    let
      hm = config.home-manager.users.${config.custom.user.login};
    in
    {
      custom = {
        inherit ignores;
        backupIgnores = mkBackupIgnores hm [
          "OrbStack"
          "Library/Application Support"
          "Library/Caches"
          "Library/CloudStorage"
          "Library/Containers/*/Data/Library/Caches"
          "Library/Developer/CoreSimulator"
          "Library/Developer/Xcode/* DeviceSupport"
          "Library/Developer/Xcode/DerivedData"
          "Library/Group Containers/*/Library/Caches"
          # sparse disk image of OrbStack with an apparent size of 8 TB
          "Library/Group Containers/HUAQ24HBR6.dev.orbstack"
          "Library/Logs"
          "Library/Metadata/CoreSpotlight"
          # installed by the casks of homebrew and copied by home-manager
          "Library/Fonts"
          hm.targets.darwin.copyApps.directory
        ];
      };
    };
  flake.modules.homeManager.default.custom = { inherit ignores; };
}
