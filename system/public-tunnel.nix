# Second WireGuard network: puts the desktop on the public address of the server.
#
# Every TCP/UDP port that the server does not use itself is sent to the same port
# of the desktop. What is reachable is decided there: the desktop side is down and
# all of its ports are closed until `pub open` is run.
{
  config,
  lib,
  ...
}: let
  wan = "ens18";
  tunnel = "wg-pub";
  listenPort = 51821;
  desktop = "10.78.0.2";

  # Ports open in the server firewall stay with the server.
  opened = lib.attrValues config.networking.firewall.allInterfaces;
  reserved = proto:
    lib.concatStringsSep ", " (
      map toString (lib.concatMap (i: i."allowed${proto}Ports") opened)
      ++ map (r: "${toString r.from}-${toString r.to}") (lib.concatMap (i: i."allowed${proto}PortRanges") opened)
    );
in {
  networking.wireguard.interfaces.${tunnel} = {
    ips = ["10.78.0.1/24"];
    inherit listenPort;
    privateKeyFile = config.age.secrets."wireguard-server-key".path;
    peers = [
      {
        # spice-must-flow, same key as in wg0
        publicKey = "1jUtI3aE3LlRs6fj2STqgt76lUiDOWk6rLdZYlBsKCA=";
        allowedIPs = ["${desktop}/32"];
      }
    ];
  };

  networking.firewall.allowedUDPPorts = [listenPort];

  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

  networking.nftables.tables.public-tunnel = {
    family = "ip";
    content = ''
      set reserved_tcp {
        type inet_service
        flags interval
        auto-merge
        elements = { ${reserved "TCP"} }
      }

      set reserved_udp {
        type inet_service
        flags interval
        auto-merge
        elements = { ${reserved "UDP"} }
      }

      # Runs after the NAT of Docker, Podman and networking.nat, so a port
      # published by a running container on the server wins.
      chain pre {
        type nat hook prerouting priority dstnat + 10; policy accept;

        iifname "${wan}" fib daddr type local tcp dport != @reserved_tcp dnat to ${desktop}
        iifname "${wan}" fib daddr type local udp dport != @reserved_udp dnat to ${desktop}
      }

      # The desktop answers through the tunnel only when it sees the tunnel
      # address as the source. Its price: players share one IP there.
      chain post {
        type nat hook postrouting priority srcnat; policy accept;

        iifname "${wan}" oifname "${tunnel}" masquerade
      }
    '';
  };
}
