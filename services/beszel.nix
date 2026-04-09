{ ... }:
{
	services.beszel.hub.enable = true;
	services.beszel.hub.port = 3002;
	services.beszel.agent = {
		enable = true;
		openFirewall = true;
		environment.KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE5t2xCGjHtNTKUOegApIM9fLpMPFvkAiCqBa0d4eP+W";
	};

	services.nginx = {
	    virtualHosts = {
	      "mon.zenisoft.net.ua" = {
	        forceSSL = true;
	        enableACME = true;
	        locations."/" = {
	          proxyPass = "http://127.0.0.1:3002";
	          proxyWebsockets = true;
	          extraConfig = ''
	            proxy_set_header Host $host;
	            proxy_set_header X-Real-IP $remote_addr;
	            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
	            proxy_set_header X-Forwarded-Proto $scheme;
	            proxy_buffering off;
	          '';
	        };
	      };
	    };
	  };	
}
