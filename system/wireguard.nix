{config, ...}: {
  age.secrets."wireguard-server-key" = {
    file = ../secrets/wireguard-server-key.age;
    owner = "root";
    group = "root";
    mode = "0400";
  };

  networking.wireguard.interfaces.wg0 = {
    ips = ["10.77.0.1/24"];
    listenPort = 51820;
    privateKeyFile = config.age.secrets."wireguard-server-key".path;
    peers = [
      {
        # phone
        publicKey = "pLE5TRlnZea3zXYPb8jO+1HbvCX7FXkmTZiRqSCSoVg=";
        allowedIPs = ["10.77.0.2/32"];
      }
      {
        # spice-must-flow
        publicKey = "1jUtI3aE3LlRs6fj2STqgt76lUiDOWk6rLdZYlBsKCA=";
        allowedIPs = ["10.77.0.3/32"];
      }
      {
      	# strongbad
      	publicKey = "bAz3bqNuzkgXvB8dBXJBH2HslKXb7djXYLNCwHLzfR8=";
      	allowedIPs = ["10.77.0.4/32"];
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
