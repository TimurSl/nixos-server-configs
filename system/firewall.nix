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
    22565
    #25565
    5432
    7878
    8989
    9696
  ] ++ config.services.openssh.ports;

  networking.firewall.extraInputRules = ''
    tcp dport 25565 ip saddr { ${lib.concatStringsSep ", " blockedMinecraftIPs} } reject with tcp reset
  '';

  systemd.sockets.minecraft-ip-logger = {
    description = "Minecraft IP logger socket";
    wantedBy = [ "sockets.target" ];
    listenStreams = [ "22565" ];
    socketConfig = {
      Accept = true;
      NoDelay = true;
    };
  };

  systemd.services."minecraft-ip-logger@" = {
    description = "Minecraft IP logger connection handler";
    serviceConfig = {
      StandardInput = "socket";
      StandardOutput = "journal";
      StandardError = "journal";
      PrivateTmp = true;
    };
    script = ''
      echo "minecraft-ip-logger connection from $REMOTE_ADDR:$REMOTE_PORT"
    '';
  };
}
