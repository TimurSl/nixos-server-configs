{ ... }:
{
	services.nginx = {
	   virtualHosts = {
	     "api.zenisoft.net.ua" = {
	       forceSSL = true;
	       enableACME = true;
	       locations."/lastfm" = {
	         proxyPass = "http://127.0.0.1:8777";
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
