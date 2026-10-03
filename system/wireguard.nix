{config, ...}: {
  age.secrets."wireguard-server-key" = {
    file = ../secrets/wireguard-server-key.age;
    owner = "root";
    group = "root";
    mode = "0400";
  };

  # Private management network. Add only explicitly approved client public
  # keys to `peers`; no peer is trusted implicitly by this module.
  networking.wireguard.interfaces.wg0 = {
    ips = ["10.77.0.1/24"];
    listenPort = 51820;
    privateKeyFile = config.age.secrets."wireguard-server-key".path;
    peers = [
      {
        # primary-client
        publicKey = "pLE5TRlnZea3zXYPb8jO+1HbvCX7FXkmTZiRqSCSoVg=";
        allowedIPs = ["10.77.0.2/32"];
      }
      {
        # spice-must-flow / Open Dub desktop
        publicKey = "8MlGcRn6H1kTMlRi7SwO3nw9f2+dEerMjBoNFEv8cQo=";
        allowedIPs = ["10.77.0.3/32"];
      }
    ];
  };

  networking.firewall.allowedUDPPorts = [51820 10810];

  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

  networking.nat = {
    enable = true;
    externalInterface = "ens18";
    internalInterfaces = ["wg0"];

    forwardPorts = [
      {
        sourcePort = 10810;
        proto = "udp";
        destination = "10.77.0.3:10810";
      }
    ];
  };
}
