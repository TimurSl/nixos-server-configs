{ config, lib, ... }:
let
  blockedMinecraftIPs = [
    "185.242.3.173"
    "51.159.149.103"
    "172.86.114.38"
    "135.181.182.250"
    "179.43.140.216"
    "185.150.0.117"
    "176.65.134.39"
  ];
in
{
  networking.nftables.enable = true;

  networking.firewall.allowedTCPPorts = [
    80
    443
    2022
    25565
    5432
    7878
    8989
    9696
  ] ++ config.services.openssh.ports;

  networking.firewall.extraInputRules = ''
    tcp dport 25565 ip saddr { ${lib.concatStringsSep ", " blockedMinecraftIPs} } reject with tcp reset
    tcp dport 25565 ct state new log prefix "MC_CONNECT: " level info
  '';

  systemd.sockets.minecraft-ip-logger = lib.mkForce {};
  systemd.services."minecraft-ip-logger@" = lib.mkForce {};
}
