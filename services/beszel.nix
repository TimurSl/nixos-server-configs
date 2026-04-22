{ config, ... }:
{
	services.beszel.hub.enable = true;
	services.beszel.hub.port = 3002;
	services.beszel.agent = {
		enable = true;
		openFirewall = true;
		environment.KEY_FILE = config.age.secrets."beszel-agent-key".path;
	};

	age.secrets."beszel-agent-key" = {
		file = ../secrets/beszel-agent-key.age;
		mode = "0400";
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
