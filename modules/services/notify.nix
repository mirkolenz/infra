# Failed services of NixOS and failed backups of macOS notify the ntfy server of the homelab,
# which is reachable from the LAN and the tailnet.
let
  notify =
    { lib, ... }:
    {
      custom.notify = {
        enable = lib.mkDefault true;
        server = "https://ntfy.lenz.casa";
        topic = "infra";
      };
    };
in
{
  flake.modules.nixos.default = notify;
  flake.modules.darwin.default = notify;
}
