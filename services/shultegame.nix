{ config, ... }:
let
  user = "shulteweb";
  dir = "/var/www/shulte";
in
{
  services.nginx.virtualHosts."shulte.zenisoft.net.ua" = {
    root = "/var/www/shulte";
    enableACME = true;
    forceSSL = true;

    locations."/" = {
      tryFiles = "$uri $uri/ =404";
    };
  };
  systemd.tmpfiles.rules = [
    "d ${dir} 0775 ${user} nginx -"
  ];
  users.users.${user} = {
    isNormalUser = true;
    home = dir;
    createHome = true;
  };
}
