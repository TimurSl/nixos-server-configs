{ lib, config, pkgs, ... }:
let
  domain = "obsidian.zenisoft.net.ua";
  port = 5984;
  dbName = "obsidian";
  adminUser = "admin";
in
{
  age.secrets."obsidian.env" = {
    file = ../secrets/obsidian.env.age;
    owner = "couchdb";
    mode = "0400";
  };

  services.couchdb = {
    enable = true;
    port = port;
    databaseDir = "/var/lib/couchdb";
    adminUser = adminUser;
    adminPass = "placeholder"; # перезапишется через ExecStartPre

    extraConfig = {
      chttpd = {
        bind_address = "127.0.0.1";
        port = toString port;
      };
      httpd.enable_cors = "true";
      cors = {
        origins = "app://obsidian.md,capacitor://localhost,http://localhost";
        credentials = "true";
        methods = "GET,PUT,POST,HEAD,DELETE";
        headers = "accept,authorization,content-type,origin,referer";
      };
      chttpd_auth.require_valid_user = "true";
      couchdb.single_node = "true";
    };
  };

  systemd.services.couchdb.serviceConfig.ExecStartPre =
    let script = pkgs.writeShellScript "couchdb-inject-pass" ''
      set -eu
      PASS=$(cat ${config.age.secrets."obsidian.env".path})
      # nixos модуль пишет ini в /etc/couchdb/local.ini — патчим его
      INI=$(find /etc/couchdb -name "*.ini" 2>/dev/null | head -1)
      if [ -n "$INI" ]; then
        ${pkgs.gnused}/bin/sed -i "s|^${adminUser} = .*|${adminUser} = $PASS|" "$INI"
      fi
    '';
    in [ "+${script}" ];

  systemd.services.couchdb-setup = {
    description = "CouchDB initial setup for Obsidian LiveSync";
    after = [ "couchdb.service" ];
    requires = [ "couchdb.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      set -eu
      BASE="http://127.0.0.1:${toString port}"
      PASS=$(cat ${config.age.secrets."obsidian.env".path})

      for i in $(seq 1 30); do
        ${pkgs.curl}/bin/curl -sf "$BASE/_up" && break
        sleep 1
      done

      for db in _users _replicator; do
        ${pkgs.curl}/bin/curl -sf -u "${adminUser}:$PASS" -X PUT "$BASE/$db" || true
      done

      ${pkgs.curl}/bin/curl -sf -u "${adminUser}:$PASS" -X PUT "$BASE/${dbName}" || true
    '';
  };

  services.nginx.virtualHosts.${domain} = lib.nginx.mkProxy port ''
    proxy_read_timeout 3600s;
    proxy_connect_timeout 60s;
    send_timeout 3600s;
  '';
}
