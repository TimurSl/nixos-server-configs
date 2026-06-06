{
  lib,
  config,
  pkgs,
  ...
}: let
  mkProxy = port: extraConfig: {
    forceSSL = true;
    enableACME = true;
    locations."/" = {
      proxyPass = "http://127.0.0.1:${toString port}";
      proxyWebsockets = true;
      recommendedProxySettings = false;
      extraConfig =
        ''
          proxy_set_header Host $host;
          proxy_set_header X-Forwarded-Host $host;
          proxy_set_header X-Forwarded-Server $hostname;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;
          proxy_buffering off;
        ''
        + extraConfig;
    };
  };
in {
  services.sonarr = {
    enable = true;
    openFirewall = false;
  };
  services.radarr = {
    enable = true;
    openFirewall = false;
  };

  services.prowlarr = {
    enable = true;
    openFirewall = false;
  };

  services.jellyfin = {
    enable = true;
    openFirewall = false;
  };

  services.qbittorrent = {
    enable = true;
    openFirewall = false;
    webuiPort = 8082;
    serverConfig = {
      LegalNotice.Accepted = true;
      Preferences.WebUI = {
        HostHeaderValidation = false;
        SecureCookie = true;
      };
    };
  };

  users.groups.media = {};

  users.users.media = {
    isSystemUser = true;
    group = "media";
  };

  systemd.tmpfiles.rules = [
    "d /media/downloads 0775 licking media -"
    "d /media/tv        0775 licking media -"
  ];

  systemd.services.sonarr.serviceConfig.User = "sonarr";
  systemd.services.radarr.serviceConfig.User = "radarr";
  systemd.services.jellyfin.serviceConfig.User = "jellyfin";

  users.users.sonarr.extraGroups = ["sonarr" "media"];
  users.users.radarr.extraGroups = ["radarr" "media"];
  users.users.jellyfin.extraGroups = ["jellyfin" "media"];
  users.users.qbittorrent = {
    isSystemUser = true;
    group = "qbittorrent";
    extraGroups = ["media"];
  };
  users.groups.qbittorrent = {};

  services.nginx = {
    virtualHosts = {
      "sonarr.zenisoft.net.ua" = mkProxy 8989 "";
      "radarr.zenisoft.net.ua" = mkProxy 7878 "";
      "prowlarr.zenisoft.net.ua" = mkProxy 9696 "";
      "jelly.zenisoft.net.ua" = mkProxy 8096 "";
      "ttv.zenisoft.net.ua" = mkProxy 8766 "";
      "qq.zenisoft.net.ua" = mkProxy 8082 ''
        proxy_cookie_path / "/; Secure; HttpOnly; SameSite=None";
      '';
    };
  };
}
