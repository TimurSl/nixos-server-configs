{
  config,
  lib,
  pkgs,
  customPkgs,
  ...
}: let
  port = 3001;
  domain = "docs.larpdhq.org";
  user = "docmost";
  docmost = pkgs.callPackage ../packages/docmost.nix {inherit lib;};
in {
  age.secrets."docmost.secret" = {
    file = ../secrets/docmost.secret.age;
    owner = user;
    mode = "0400";
  };

  age.secrets."docmost.db-pass" = {
    file = ../secrets/docmost.db-pass.age;
    owner = user;
    mode = "0400";
  };

  age.secrets."docmost.smtp-pass" = {
    file = ../secrets/docmost.smtp-pass.age;
    owner = user;
    mode = "0400";
  };

  services.postgresql = {
    ensureDatabases = [user];
    ensureUsers = [
      {
        name = user;
        ensureDBOwnership = true;
      }
    ];
  };

  services.redis.servers.docmost = {
    enable = true;
    port = 6380;
    bind = "127.0.0.1";
  };

  users.users.${user} = {
    isSystemUser = true;
    group = user;
    home = "/var/lib/docmost";
    createHome = true;
  };
  users.groups.${user} = {};

  systemd.tmpfiles.rules = [
    "d /var/lib/docmost/data/storage 0750 ${user} ${user} -"
  ];

  systemd.services.docmost = {
    description = "Docmost wiki";
    after = ["network.target" "postgresql.service" "redis-docmost.service"];
    requires = ["postgresql.service" "redis-docmost.service"];
    wantedBy = ["multi-user.target"];

    serviceConfig = {
      Type = "simple";
      User = user;
      Group = user;
      ExecStartPre = [
        "+${pkgs.writeShellScript "docmost-pre" ''
          rm -rf /var/lib/docmost/run
          mkdir -p /var/lib/docmost/run
          cp -r ${docmost}/share/docmost /var/lib/docmost/run/app
          chown -R ${user}:${user} /var/lib/docmost/run
          chmod -R u+w /var/lib/docmost/run
          mkdir -p /var/lib/docmost/run/data/storage
          chown -R ${user}:${user} /var/lib/docmost/run/data
        ''}"
      ];

      ExecStart = pkgs.writeShellScript "docmost-start" ''
              export APP_SECRET=$(cat ${config.age.secrets."docmost.secret".path})
              export DB_PASS=$(cat ${config.age.secrets."docmost.db-pass".path})
              DB_PASS_ENCODED=$(${pkgs.nodejs_22}/bin/node -e "process.stdout.write(encodeURIComponent(process.env.DB_PASS))")
              export DATABASE_URL="postgresql://docmost:$DB_PASS_ENCODED@127.0.0.1:5432/docmost"
              export REDIS_URL="redis://127.0.0.1:6380"
              export PORT=${toString port}
              export NODE_ENV=production
              export MAIL_DRIVER=smtp
              export SMTP_HOST=mail.adm.tools
              export SMTP_PORT=587
              export SMTP_USERNAME=no-reply@zenisoft.net.ua
              export SMTP_PASSWORD=$(cat ${config.age.secrets."docmost.smtp-pass".path})
              export SMTP_SECURE=false
              export MAIL_FROM_ADDRESS=no-reply@zenisoft.net.ua
              export MAIL_FROM_NAME=Docmost
        export APP_URL=https://docs.larpdhq.org
              cd /var/lib/docmost/run/app
              exec ${pkgs.nodejs_22}/bin/node apps/server/dist/main.js
      '';
      Restart = "always";
      RestartSec = "10s";
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };

  services.nginx.virtualHosts.${domain} = lib.nginx.mkProxy port "
  	client_max_body_size 100m;
	gzip on;
	gzip_types text/plain text/css application/json application/javascript text/xml application/xml image/svg+xml;
	gzip_min_length 1000;
  ";
}
