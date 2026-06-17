{
  config,
  lib,
  ...
}: {
  services.authentik = {
    enable = true;
    environmentFile = config.age.secrets."authentik-env".path;
  };

  age.secrets."authentik-env" = {
    file = ../secrets/authentik.env.age;
  };

  services.nginx.virtualHosts."auth.zenisoft.net.ua" = lib.nginx.mkProxy 9000 "";
}
