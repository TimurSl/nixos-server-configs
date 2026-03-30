{ lib, ... }:
let
  mkProxy = port: extraConfig: {
    forceSSL = true;
    enableACME = true;

    locations."/" = {
      proxyPass = "http://127.0.0.1:${toString port}";
      proxyWebsockets = true;

      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-For $remote_addr;
      '' + extraConfig;
    };
  };
in
{
  services.sonarr = {
    openFirewall = false;
  };

  services.radarr = {
    openFirewall = false;
  };

  services.prowlarr = {
    openFirewall = false;
  };

  users.groups.media = {};
  
  users.users.media = {
    isSystemUser = true;
    group = "media";
  };

  users.users.sonarr.extraGroups = [ "media" ];
  users.users.radarr.extraGroups = [ "media" ];

  services.nginx = {
    virtualHosts = {
      "sonarr.zenisoft.net.ua" = mkProxy 8989 "";
      "radarr.zenisoft.net.ua" = mkProxy 7878 "";
      "prowlarr.zenisoft.net.ua" = mkProxy 9696 "";
      "jelly.zenisoft.net.ua" = mkProxy 8096 "";
      "qq.zenisoft.net.ua" = mkProxy 8080 ''
        proxy_cookie_path / "/; Secure; HttpOnly; SameSite=None";
      '';
    };
  };
}
