{
  config,
  ...
}: {
  services.authentik = {
    enable = true;
    createDatabase = true;
    environmentFile = config.age.secrets."authentik-env".path;
    settings.listen = {
      http = "127.0.0.1:9000";
      trusted_proxy_cidrs = [
        "127.0.0.1/32"
        "::1/128"
      ];
    };
  };

  age.secrets."authentik-env" = {
    file = ../secrets/authentik.env.age;
  };

  services.nginx.virtualHosts."auth.zenisoft.net.ua" = {
    forceSSL = true;
    enableACME = true;

    locations."/" = {
      proxyPass = "http://127.0.0.1:9000";
      proxyWebsockets = true;
      recommendedProxySettings = false;
      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-Host $host;
        proxy_set_header X-Forwarded-Server $hostname;
        proxy_buffering off;
      '';
    };
  };
}
