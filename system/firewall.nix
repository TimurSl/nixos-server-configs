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
	iptables -A INPUT -p tcp --dport 25565 -s 51.159.149.103 -j REJECT 
	iptables -A INPUT -p tcp --dport 25565 -s 172.86.114.38 -j REJECT 
	iptables -A INPUT -p tcp --dport 25565 -s 135.181.182.250 -j REJECT
	iptables -A INPUT -p tcp --dport 25565 -s 179.43.140.216 -j REJECT
	iptables -A INPUT -p tcp --dport 25565 -s 185.150.0.117 -j REJECT
	iptables -A INPUT -p tcp --dport 25565 -s 176.65.134.39 -j REJECT 
  '';
	
}
