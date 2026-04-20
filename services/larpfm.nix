{ config,  ... }:
{	
	services.larpfm = {
	  enable = true;
	  port = 5000;
	  user  = "larpfm";
	  group = "larpfm";
	  hostname = "fm.larpdhq.org";
	  secretKeyFile = config.age.secrets."larpfm-secret".path;
	  environmentFile = config.age.secrets."larpfm-env".path;
	};

	age.secrets."larpfm-secret" = {
	  file = ../secrets/larpfm.secret.age;
	  owner = "larpfm";
	  mode  = "0400";
	};

	age.secrets."larpfm-env" = {
		file = ../secrets/larpfm.env.age;
		owner = "larpfm";
		mode = "0400";
	};

	services.nginx = {
	    virtualHosts = {
	      "fm.larpdhq.org" = {
	        forceSSL = true;
	        enableACME = true;
	        locations."/" = {
	          proxyPass = "http://127.0.0.1:5000";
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

	services.flake-cd = {
	  inputs = [ "larp-fm" ];
	};
}
