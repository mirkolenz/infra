# Lets macpro unlock its disks at boot, so they stay locked if it is stolen and leaves the LAN.
{
  configurations.nixos.raspi.module = {
    services.tang = {
      enable = true;
      # private networks, which leaves out the tailnet
      ipAddressAllow = [
        "10.0.0.0/8"
        "172.16.0.0/12"
        "192.168.0.0/16"
      ];
    };

    networking.firewall.allowedTCPPorts = [ 7654 ];
  };
}
