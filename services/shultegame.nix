{shulte-game, ...}: {
  services.nginx.virtualHosts."shulte.zenisoft.net.ua" = {
    root = shulte-game;
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      tryFiles = "$uri $uri/ =404";
    };
  };
}
