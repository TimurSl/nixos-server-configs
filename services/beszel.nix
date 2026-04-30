{ config, lib, ... }:
{
	services.beszel.hub.enable = true;
	services.beszel.hub.port = 3002;
	services.beszel.agent = {
		enable = true;
		openFirewall = true;
		environment = {
		    PORT = "45876";     
		    KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE5t2xCGjHtNTKUOegApIM9fLpMPFvkAiCqBa0d4eP+W"; # SSH-ключ из хаба (Settings → SSH Keys)
	  	};
	};

	services.nginx = {
	    virtualHosts = {
	      "mon.zenisoft.net.ua" = lib.nginx.mkProxy 3002 "";
	    };
	  };
}
