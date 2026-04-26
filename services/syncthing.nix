{lib,...}:
{
  services.syncthing = {
    enable = true;

    user = "syncthing";
    group = "syncthing";

    dataDir = "/var/lib/syncthing";
    configDir = "/var/lib/syncthing/.config/syncthing";

    openDefaultPorts = true;
    guiAddress = "127.0.0.1:8384";
  };

  users.users.syncthing = {
    isSystemUser = true;
    group = "syncthing";
    home = "/var/lib/syncthing";
    createHome = true;
  };

  users.groups.syncthing = {};

  services.nginx.virtualHosts."sync.zenisoft.net.ua" = {
    forceSSL = true;
    enableACME = true;
  
    locations."/" = {
      proxyPass = "http://127.0.0.1:8384";
      proxyWebsockets = true;
      extraConfig = ''
        proxy_set_header Host 127.0.0.1:8384;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_buffering off;
      '';
    };
  };
}
