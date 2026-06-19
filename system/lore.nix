{
  lib,
  config,
  ...
}: let
  grpcLocation = {
    extraConfig = ''
      grpc_pass grpc://127.0.0.1:41337;
      grpc_set_header Host $host;
      grpc_set_header X-Real-IP $remote_addr;
      grpc_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
      grpc_set_header X-Forwarded-Proto $scheme;
    '';
  };
in {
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
        jwt_audience = ["lore.zenisoft.net.ua"];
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
  services.nginx.virtualHosts."lore.zenisoft.net.ua" = lib.recursiveUpdate (lib.nginx.mkProxy 41339 "") {
    locations."/lore." = grpcLocation;
    locations."/urc." = grpcLocation;
    locations."/epic_urc." = grpcLocation;
  };

  # Reverse proxy for the Lore CLI gRPC API.
  services.nginx.virtualHosts."lore-grpc.zenisoft.net.ua" = {
    forceSSL = true;
    enableACME = true;

    locations."/" = grpcLocation;
  };
}
