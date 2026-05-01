{ lib, config, pkgs, ... }:

let
  domain = "obsidian.zenisoft.net.ua";
  port = 5984;
  dbName = "obsidian";
in
{
  services.couchdb = {
    port = port;
    dataDir = "/var/lib/couchdb";

    extraConfig = ''
      [chttpd]
      bind_address = 127.0.0.1
      port = ${toString port}

      [httpd]
      enable_cors = true

      [cors]
      origins = app://obsidian.md,capacitor://localhost,http://localhost
      credentials = true
      methods = GET,PUT,POST,HEAD,DELETE
      headers = accept,authorization,content-type,origin,referer

      [chttpd_auth]
      require_valid_user = true

      [couchdb]
      single_node = true
    '';
  };

  systemd.services.couchdb-setup = {
    description = "CouchDB initial setup for Obsidian LiveSync";
    after = [ "couchdb.service" ];
    requires = [ "couchdb.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      EnvironmentFile = config.age.secrets."obsidian.env".path;
    };
    script = ''
      set -eu
      BASE="http://127.0.0.1:${toString port}"

      for i in $(seq 1 30); do
        ${pkgs.curl}/bin/curl -sf "$BASE/_up" && break
        sleep 1
      done

      ${pkgs.curl}/bin/curl -sf -X PUT \
        "$BASE/_node/_local/_config/admins/$COUCHDB_ADMIN" \
        -d "\"$COUCHDB_PASSWORD\"" || true

      AUTH="-u $COUCHDB_ADMIN:$COUCHDB_PASSWORD"

      for db in _users _replicator; do
        ${pkgs.curl}/bin/curl -sf $AUTH -X PUT "$BASE/$db" || true
      done

      ${pkgs.curl}/bin/curl -sf $AUTH -X PUT "$BASE/${dbName}" || true

      ${pkgs.curl}/bin/curl -sf $AUTH -X POST \
        "$BASE/_cluster_setup" \
        -H "Content-Type: application/json" \
        -d '{"action":"enable_single_node","bind_address":"127.0.0.1","port":${toString port},"singlenode":true}' || true
    '';
  };

  services.nginx.virtualHosts.${domain} = lib.mkProxy port ''
    proxy_read_timeout 3600s;
    proxy_connect_timeout 60s;
    send_timeout 3600s;
  '';

  age.secrets."obsidian.env" = {
    file = ../secrets/obsidian.env.age;
    owner = "root";
    mode = "0400";
  };
}
