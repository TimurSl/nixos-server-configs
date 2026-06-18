{
  config,
  lib,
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

  services.nginx.virtualHosts."auth.zenisoft.net.ua" = lib.nginx.mkProxy 9000 ''
    proxy_http_version 1.1;
    proxy_set_header Host $http_host;
    proxy_set_header X-Forwarded-Host $http_host;
  '';
}
