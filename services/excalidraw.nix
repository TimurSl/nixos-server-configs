{ pkgs, lib, config, ... }:

let
  domain = "board.larpdhq.org";
  webroot = "/var/www/excalidraw";
  roomPort = 3002;
  storagePort = 8765;

  excalidraw = pkgs.callPackage ../packages/excalidraw.nix { inherit lib; };
  excalidrawRoom = pkgs.callPackage ../packages/excalidraw-room.nix { inherit lib; };
  excalidrawStorage = pkgs.callPackage ../packages/excalidraw-storage-backend.nix { inherit lib; };
in
{
  users.users.excalidraw-room = lib.systemUser.mkSystemUser "excalidraw-room" {};
  users.groups.excalidraw-room = {};

  users.users.excalidraw-storage = lib.systemUser.mkSystemUser "excalidraw-storage" {};
  users.groups.excalidraw-storage = {};

  systemd.tmpfiles.rules = [
    "d ${webroot} 0755 nginx nginx -"
  ];

  system.activationScripts.excalidraw = {
    text = ''
      ${pkgs.rsync}/bin/rsync -a --delete ${excalidraw}/ ${webroot}/
      chown -R nginx:nginx ${webroot}
    '';
    deps = [];
  };

  systemd.services.excalidraw-room = {
    description = "Excalidraw Room (collaboration websocket)";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "simple";
      User = "excalidraw-room";
      Group = "excalidraw-room";
      ExecStart = "${excalidrawRoom}/bin/excalidraw-room";
      Environment = [
        "PORT=${toString roomPort}"
        "NODE_ENV=production"
      ];
      Restart = "always";
      RestartSec = "5s";
      NoNewPrivileges = true;
    };
  };

  systemd.services.excalidraw-storage = {
    description = "Excalidraw Storage Backend";
    after = [ "network.target" "redis.service" ];
    wants = [ "redis.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "simple";
      User = "excalidraw-storage";
      Group = "excalidraw-storage";
      ExecStart = "${excalidrawStorage}/bin/excalidraw-storage-backend";
      Environment = [
        "PORT=${toString storagePort}"
        "NODE_ENV=production"
        "STORAGE_URI=redis://127.0.0.1:6379"
        "STORAGE_TTL=2592000000" 
      ];
      Restart = "always";
      RestartSec = "5s";
      NoNewPrivileges = true;
    };
  };

  services.nginx.virtualHosts.${domain} = {
    forceSSL = true;
    enableACME = true;
    root = webroot;

    locations."/" = {
      tryFiles = "$uri $uri/ /index.html";
      extraConfig = ''
        add_header Cache-Control "public, max-age=3600";
      '';
    };

    locations."~* \\.(js|css|woff2|png|ico|svg)$" = {
      extraConfig = ''
        add_header Cache-Control "public, max-age=31536000, immutable";
        try_files $uri =404;
      '';
    };

    locations."/api/v2" = {
      proxyPass = "http://127.0.0.1:${toString storagePort}";
      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_buffering off;
        client_max_body_size 50m;
      '';
    };

    # Room — websocket для live-коллаба
    locations."/socket.io" = {
      proxyPass = "http://127.0.0.1:${toString roomPort}";
      proxyWebsockets = true;
      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_buffering off;
        proxy_read_timeout 86400s;
      '';
    };
  };
}
