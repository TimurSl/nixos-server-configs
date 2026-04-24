{ config, lib, ... }:
{
	services.beszel.hub.enable = true;
	services.beszel.hub.port = 3002;
#	services.beszel.agent = {
#		enable = true;
#		openFirewall = true;
#	};

	services.nginx = {
	    virtualHosts = {
	      "mon.zenisoft.net.ua" = lib.nginx.mkProxy 3002 "";
	    };
	  };
}
