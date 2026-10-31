{
  lib,
  config,
  ...
}: {
  services.twitch-drops-miner = {
    enable = true;
    port = 8235;
    dataDir = "/var/lib/twitch-drops-miner";
  };

  age.secrets."ttv-auth" = {
    file = ../secrets/ttv-auth.age;
    owner = "nginx";
    group = "nginx";
    mode = "0400";
  };

#   services.nginx.virtualHosts."ttvbot.zenisoft.net.ua" = {
#     forceSSL = true;
#     enableACME = true;
# 
#     basicAuthFile = config.age.secrets."ttv-auth".path;
# 
#     locations."/" = {
#       proxyPass = "http://127.0.0.1:8235";
#       proxyWebsockets = true;
#     };
#   };
}
