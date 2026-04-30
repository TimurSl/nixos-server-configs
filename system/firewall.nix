{ config, ... }:
{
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
  networking.firewall.extraCommands = ''
    iptables -N DOCKER || true
    iptables -N DOCKER-USER || true
    iptables -N DOCKER-FORWARD || true

    iptables -A INPUT -p tcp --dport 25565 -s 185.242.3.173 -j REJECT
  '';
	
}
