{ pkgs, lib, config, ... }:

let
  domain  = "draw.larpdhq.org";
  port    = 3005;
  user    = "excalidash";
  dataDir = "/var/lib/excalidash";
  webroot = "/var/www/excalidash";

  excalidash = pkgs.callPackage ../packages/excalidash.nix { inherit lib; };
in
{
  age.secrets."excalidash.env" = {
    file  = ../secrets/excalidash.env.age;
    owner = user;
    mode  = "0400";
  };

  users.users.${user} = {
    isSystemUser = true;
    group        = user;
    home         = dataDir;
    createHome   = true;
  };
  users.groups.${user} = {};

  systemd.tmpfiles.rules = [
    "d ${dataDir} 0750 ${user} ${user} -"
    "d ${webroot} 0755 nginx nginx -"
  ];

  system.activationScripts.excalidash-frontend = {
    text = ''
      ${pkgs.rsync}/bin/rsync -a --delete ${excalidash.frontend}/ ${webroot}/
      chown -R nginx:nginx ${webroot}
    '';
    deps = [];
  };

  systemd.services.excalidash = {
    description = "ExcaliDash backend (Express + Prisma + Socket.IO)";
    after       = [ "network.target" ];
    wantedBy    = [ "multi-user.target" ];

    serviceConfig = {
      Type  = "simple";
      User  = user;
      Group = user;

      ExecStartPre = pkgs.writeShellScript "excalidash-pre" ''
        cd ${excalidash.backend}/share/excalidash-backend
        export DATABASE_URL="file:${dataDir}/excalidash.db"
        export PRISMA_QUERY_ENGINE_TYPE=library
        export PRISMA_CLI_QUERY_ENGINE_TYPE=library
        ${pkgs.nodejs_22}/bin/npx prisma db push --skip-generate
      '';

      ExecStart = pkgs.writeShellScript "excalidash-start" ''
        export JWT_SECRET=$(grep '^JWT_SECRET=' ${config.age.secrets."excalidash.env".path} | cut -d= -f2-)
        export CSRF_SECRET=$(grep '^CSRF_SECRET=' ${config.age.secrets."excalidash.env".path} | cut -d= -f2-)
        export DATABASE_URL="file:${dataDir}/excalidash.db"
        export NODE_ENV=production
        export PORT=${toString port}
        export FRONTEND_URL=https://${domain}
        export TRUST_PROXY=1
        export UPDATE_CHECK_OUTBOUND=false
        export PRISMA_QUERY_ENGINE_TYPE=library
        export PRISMA_CLI_QUERY_ENGINE_TYPE=library
        exec ${excalidash.backend}/bin/excalidash-backend
      '';

      Restart    = "always";
      RestartSec = "10s";

      NoNewPrivileges = true;
      PrivateTmp      = true;
    };
  };

  services.nginx.virtualHosts.${domain} = {
    forceSSL   = true;
    enableACME = true;
    root       = webroot;

    locations."/" = {
      tryFiles   = "$uri $uri/ /index.html";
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

    locations."/api/" = {
      proxyPass   = "http://127.0.0.1:${toString port}";
      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_buffering off;
        client_max_body_size 50m;
      '';
    };

    locations."/socket.io/" = {
      proxyPass       = "http://127.0.0.1:${toString port}";
      proxyWebsockets = true;
      extraConfig     = ''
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
