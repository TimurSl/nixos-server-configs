{
  config,
  lib,
  ...
}: {
  services.authentik = {
    enable = true;
    createDatabase = true;
    environmentFile = config.age.secrets."authentik-env".path;
  };

  age.secrets."authentik-env" = {
    file = ../secrets/authentik.env.age;
  };

  services.nginx.virtualHosts."auth.zenisoft.net.ua" = lib.nginx.mkProxy 9000 ''
    proxy_set_header X-Forwarded-Host $host;
  '';
}
