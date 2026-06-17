{lib,config, ...}: {
  programs.lore = {
    enable = true;
    settings.pager = "less -FRX";
  };

  services.lore-server = {
    enable = true;
    # Automatically opens 41337 (TCP/UDP) and 41339 (TCP)
    openFirewall = true;
    settings = {
      server.grpc.port = 41337;
      server.http.port = 41339;
      server.quic.port = 41337;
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
