# The slice every unit of the module runs in, see `pkgs/by-name/kait2en/sandbox.nix`.
# Its IP filter caps theirs, so even a unit relaxed later reaches no further
# than the link-local addresses of the T2's link and AirDrop.
{
  flake.modules.nixos.apple-t2 =
    { pkgs, ... }:
    {
      systemd.slices.${pkgs.kait2en.sandbox.slice}.sliceConfig = {
        IPAddressDeny = "any";
        IPAddressAllow = pkgs.kait2en.sandbox.linkLocal;
      };
    };
}
