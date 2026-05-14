{ ... }:
let
  user = "shulteweb";
  dir = "/var/www/shulte";
in
{
  services.nginx.virtualHosts."shulte.zenisoft.net.ua" = {
    root = dir;
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      tryFiles = "$uri $uri/ =404";
    };
  };

  systemd.tmpfiles.rules = [
    "d ${dir} 0775 nginx nginx -"
  ];

  users.users.${user} = {
    isNormalUser = true;
    home = dir;
    createHome = true;
  };

  
}
