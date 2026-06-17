{
  lib,
  config,
  ...
}: {
  programs.lore = {
    enable = true;
    settings.pager = "less -FRX";
  };

  services.lore-server = {
    enable = true;
    openFirewall = true;

    settings = {
      server.grpc = {
        enabled = true;
        port = 41337;
      };

      server.http = {
        enabled = true;
        port = 41339;
      };

      server.quic = {
        enabled = true;
        port = 41337;
        verify_client_certs = false;
      };

      server.auth = {
        jwk.endpoint = "https://auth.zenisoft.net.ua/application/o/lore/jwks/";
        jwt_issuer = "https://auth.zenisoft.net.ua/application/o/lore/";
        jwt_audience = ["lore"];
      };
    };

    environmentFile = config.age.secrets."lore-secret".path;
  };
  age.secrets."lore-secret" = {
    file = ../secrets/lore.secret.age;
    owner = "lore";
    mode = "0400";
  };

  # Reverse proxy for the HTTP API/UI
  services.nginx.virtualHosts."lore.zenisoft.net.ua" = lib.nginx.mkProxy 41339 "";
}
