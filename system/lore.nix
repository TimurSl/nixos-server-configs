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
        jwt_issuer = "https://auth.lore.zenisoft.net.ua";
        jwt_audience = ["lore.zenisoft.net.ua"];
        jwk.endpoint = "https://auth.lore.zenisoft.net.ua/.well-known/jwks.json";
      };

      environment.endpoint.auth_url = "ucs-auth://auth.lore.zenisoft.net.ua";
    };

    environmentFile = config.age.secrets."lore-secret".path;
  };

  services.lore-auth-bridge = {
    enable = true;
    publicBaseUrl = "https://auth.lore.zenisoft.net.ua";
    authentik = {
      issuer = "https://auth.zenisoft.net.ua/application/o/lore/";
      clientId = "lore.zenisoft.net.ua";
      flow = "device";
    };
    jwt = {
      issuer = "https://auth.lore.zenisoft.net.ua";
      audience = ["lore.zenisoft.net.ua"];
      privateKeyPemFile = config.age.secrets."lore-auth-private-key".path;
      publicJwksJsonFile = config.age.secrets."lore-auth-jwks".path;
    };
  };

  age.secrets."lore-secret" = {
    file = ../secrets/lore.secret.age;
    owner = "lore";
    mode = "0400";
  };

  age.secrets."lore-auth-private-key" = {
    file = ../secrets/lore-auth-private.pem.age;
    owner = "lore-auth-bridge";
    mode = "0400";
  };

  age.secrets."lore-auth-jwks" = {
    file = ../secrets/lore-auth-jwks.json.age;
    owner = "lore-auth-bridge";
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

  # Reverse proxy for the UCS Auth Bridge.
  services.nginx.virtualHosts."auth.lore.zenisoft.net.ua" = lib.nginx.mkProxy 4180 "";
}
