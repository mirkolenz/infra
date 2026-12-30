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

    # An hour before the other hosts, so it is back up once macpro restarts.
    system.autoUpgrade = {
      dates = "03:00";
      rebootWindow = {
        lower = "03:00";
        upper = "04:00";
      };
    };
  };
}
