_: prev:
# The Darwin sandbox lists every path in the input closure. Skip that cost for
# local system and Home Manager builds, preserving cache hits for other packages.
let
  inherit (prev) lib;
  pattern = lib.concatStringsSep "|" [
    "activation-.+"
    "darwin-system-.+"
    "etc"
    "hm-putter\\.json"
    "home-manager-(applications|files|generation|path)"
    "nixvim"
    "nvim-treesitter-grammars"
    "packdir-start"
    "system-(applications|path)"
    "user-environment"
    "vim-pack-dir"
  ];
in
lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {
  # Wrapping the result keeps the attrs untouched, as conditional attrs would recurse through finalAttrs.
  stdenvNoCC = prev.stdenvNoCC // {
    mkDerivation =
      args:
      let
        drv = prev.stdenvNoCC.mkDerivation args;
      in
      if lib.match pattern drv.name != null then drv.overrideAttrs { __noChroot = true; } else drv;
  };
}
