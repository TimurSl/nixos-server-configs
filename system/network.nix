{ ... }:
{
  networking.hostName = "pussy";
  networking.networkmanager.enable = false;
  networking.useDHCP = false;

  networking.interfaces.ens18 = {
    ipv4.addresses = [
      {
        address = "185.229.119.209";
        prefixLength = 24;
      }
    ];
  };

  networking.defaultGateway = {
    address = "185.229.119.1";
    interface = "ens18";
  };

  networking.nameservers = [ "1.1.1.1" "8.8.8.8" ];
}
