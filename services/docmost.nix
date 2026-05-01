{ config, lib, pkgs, customPkgs, ... }:
let
  port = 3001;
  domain = "docs.zenisoft.net.ua";
  user = "docmost";
in
{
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

  services.postgresql = {
    ensureDatabases = [ user ];
    ensureUsers = [{
      name = user;
      ensureDBOwnership = true;
    }];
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
    "d /var/lib/docmost/storage 0750 ${user} ${user} -"
  ];

  systemd.services.docmost = {
    description = "Docmost wiki";
    after = [ "network.target" "postgresql.service" "redis-docmost.service" ];
    requires = [ "postgresql.service" "redis-docmost.service" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      Type = "simple";
      User = user;
      Group = user;
      ExecStart = pkgs.writeShellScript "docmost-start" ''
        export APP_SECRET=$(cat ${config.age.secrets."docmost.secret".path})
        export DB_PASS=$(cat ${config.age.secrets."docmost.db-pass".path})
        export APP_URL=https://${domain}
        export DATABASE_URL="postgresql://${user}:$DB_PASS@127.0.0.1:5432/${user}"
        export REDIS_URL="redis://127.0.0.1:6380"
        export PORT=${toString port}
        export NODE_ENV=production
        export STORAGE_DRIVER=local
        export STORAGE_LOCAL_DIR=/var/lib/docmost/storage
        exec ${customPkgs.docmost}/bin/docmost
      '';
      Restart = "always";
      RestartSec = "10s";
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };

  services.nginx.virtualHosts.${domain} = lib.nginx.mkProxy port "";
}
