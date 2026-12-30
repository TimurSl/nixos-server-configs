{
  config,
  lib,
  ...
}: let
  blockedMinecraftIPs = [
    "185.242.3.173"
    "51.159.149.103"
    "172.86.114.38"
    "135.181.182.250"
    "179.43.140.216"
    "185.150.0.117"
    "176.65.134.39"
    "172.86.114.38"
  ];
in {
  networking.nftables.enable = true;

  networking.firewall.allowedTCPPorts =
    [
      80
      443
      2022
      25565
      5432
      31982
      28080
      14004
      34197
    ]
    ++ config.services.openssh.ports;
  networking.firewall.allowedUDPPortRanges = [
    {
      from = 7777;
      to = 7810;
    }
  ];

  networking.firewall.allowedUDPPorts = [
    24454
    51820
    14006
    34197
    27018
    10999
    10998
    27019
    8769
    27515
  ];

  networking.firewall.extraInputRules = ''
    iifname "wg0" ip saddr 10.77.0.0/24 tcp dport { 38429, 9119, 38430 } accept
    tcp dport 25565 ct state new log prefix "MC_CONNECT: " level info
    tcp dport 25565 ip saddr { ${lib.concatStringsSep ", " blockedMinecraftIPs} } reject with tcp reset
    ip saddr 164.68.104.150 drop
    ip saddr 109.86.17.252 drop
  '';
}
