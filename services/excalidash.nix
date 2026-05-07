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
    "d ${dataDir}          0750 ${user} ${user} -"
    "d ${dataDir}/prisma   0750 ${user} ${user} -"
    "d ${webroot}          0755 nginx   nginx   -"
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

      ExecStartPre = [ ("+" + toString (pkgs.writeShellScript "excalidash-pre" ''
              set -e
      
              # Копируем схему и node_modules в dataDir откуда Prisma может писать
              mkdir -p ${dataDir}/app
              cp -r ${excalidash.backend}/share/excalidash-backend/. ${dataDir}/app/
              chmod -R u+w ${dataDir}/app
              chown -R ${user}:${user} ${dataDir}/app
      
              cd ${dataDir}/app
      
              export DATABASE_URL="file:${dataDir}/excalidash.db"
              export PRISMA_QUERY_ENGINE_TYPE=library
              export PRISMA_CLI_QUERY_ENGINE_TYPE=library
              export PKG_CONFIG_PATH="${pkgs.openssl.dev}/lib/pkgconfig"
              export PRISMA_ENGINES_CHECKSUM_IGNORE_MISSING=1
              export PRISMA_QUERY_ENGINE_LIBRARY="${dataDir}/app/node_modules/@prisma/engines/libquery_engine-debian-openssl-3.0.x.so.node"
              export PRISMA_SCHEMA_ENGINE_BINARY="${dataDir}/app/node_modules/@prisma/engines/schema-engine-debian-openssl-3.0.x"
      
              ${pkgs.nodejs_22}/bin/node node_modules/.bin/prisma generate
              ${pkgs.nodejs_22}/bin/node node_modules/.bin/tsc --project ${dataDir}/app/tsconfig.json
              ${pkgs.nodejs_22}/bin/node node_modules/.bin/prisma db push --skip-generate

      		  chown ${user}:${user} ${dataDir}/excalidash.db 2>/dev/null || true
              chown -R ${user}:${user} ${dataDir}/app
            '')) ];

      ExecStart = pkgs.writeShellScript "excalidash-start" ''
              export JWT_SECRET=$(grep '^JWT_SECRET=' ${config.age.secrets."excalidash.env".path} | cut -d= -f2-)
              export CSRF_SECRET=$(grep '^CSRF_SECRET=' ${config.age.secrets."excalidash.env".path} | cut -d= -f2-)
              export DATABASE_URL="file:${dataDir}/excalidash.db"
              export NODE_ENV=production
              export PORT=${toString port}
              export FRONTEND_URL=https://${domain}
              export TRUST_PROXY=1
              export DISABLE_HTTP_REDIRECT=true
              export UPDATE_CHECK_OUTBOUND=false
              export PRISMA_QUERY_ENGINE_TYPE=library
              export PRISMA_CLI_QUERY_ENGINE_TYPE=library
              export PRISMA_ENGINES_CHECKSUM_IGNORE_MISSING=1
              export PRISMA_QUERY_ENGINE_LIBRARY="${dataDir}/app/node_modules/@prisma/engines/libquery_engine-debian-openssl-3.0.x.so.node"
              export PRISMA_SCHEMA_ENGINE_BINARY="${dataDir}/app/node_modules/@prisma/engines/schema-engine-debian-openssl-3.0.x"
              cd ${dataDir}/app
              exec ${pkgs.nodejs_22}/bin/node dist/index.js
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
      tryFiles    = "$uri $uri/ /index.html";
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
      proxyPass = "http://127.0.0.1:${toString port}/"; 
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
      proxyPass = "http://127.0.0.1:${toString port}/socket.io/";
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
