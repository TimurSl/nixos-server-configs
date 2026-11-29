{
  config,
  lib,
  ...
}: let
  domain = "anki.zenisoft.net.ua";
  port = 27701;
in {

  age.secrets."anki.pass" = {
    file = ../secrets/anki.pass.age;
    mode = "0400";
  };

  services.anki-sync-server = {
    enable = true;
    address = "127.0.0.1"; 
    inherit port;
    users = [
      {
        username = "melvi";
        passwordFile = config.age.secrets."anki.pass".path;
      }
    ];
  };

  services.nginx.virtualHosts.${domain} = lib.nginx.mkProxy port ''
    client_max_body_size 0;
    proxy_request_buffering off;
    proxy_read_timeout 3600s;
    send_timeout 3600s;
  '';
}
