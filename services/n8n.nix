{...}:
{
	services.n8n.enable = true;
	services.n8n.openFirewall = false;
	services.n8n.environment.N8N_PORT = 9876;

	services.nginx = {
	   virtualHosts = {
	     "n8n.zenisoft.net.ua" = {
	       forceSSL = true;
	       enableACME = true;
	       locations."/" = {
	         proxyPass = "http://127.0.0.1:9876";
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
