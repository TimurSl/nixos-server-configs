{
  lib,
  config,
  pkgs,
  ...
}: let
  domain = "obsidian.zenisoft.net.ua";
  port = 5984;
  adminUser = "admin";
  adminIni = "/run/couchdb/admin.ini";
  passFile = config.age.secrets."obsidian-livesync.pass".path;
in {
  age.secrets."obsidian-livesync.pass".file = ../secrets/obsidian-livesync.pass.age;

  services.couchdb = {
    enable = true;
    inherit port adminUser;
    bindAddress = "127.0.0.1";
    extraConfigFiles = [adminIni];

    extraConfig = {
      couchdb = {
        single_node = "true";
        max_document_size = "50000000";
      };
      chttpd = {
        require_valid_user = "true";
        max_http_request_size = "4294967296";
        enable_cors = "true";
      };
      chttpd_auth = {
        require_valid_user = "true";
        authentication_redirect = "/_utils/session.html";
      };
      httpd = {
        WWW-Authenticate = "Basic realm=\"couchdb\"";
        enable_cors = "true";
      };
      cors = {
        origins = "app://obsidian.md,capacitor://localhost,http://localhost";
        credentials = "true";
        headers = "accept, authorization, content-type, origin, referer";
        methods = "GET, PUT, POST, HEAD, DELETE";
        max_age = "3600";
      };
    };
  };

  systemd.services.couchdb.serviceConfig.ExecStartPre = let
    script = pkgs.writeShellScript "couchdb-admin-ini" ''
      set -eu
      install -d -m 0750 -o couchdb -g couchdb /run/couchdb
      umask 077
      printf '[admins]\n${adminUser} = %s\n' "$(tr -d '\n' < ${passFile})" > ${adminIni}
      chown couchdb:couchdb ${adminIni}
      if [ -f ${config.services.couchdb.configFile} ]; then
        ${pkgs.gnused}/bin/sed -i '/^\[admins\]/,/^\[/{/^${adminUser} *=/d}' ${config.services.couchdb.configFile}
      fi
    '';
  in ["+${script}"];

  systemd.services.couchdb-setup = {
    description = "CouchDB system databases for Obsidian LiveSync";
    after = ["couchdb.service"];
    requires = ["couchdb.service"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      set -eu
      BASE="http://127.0.0.1:${toString port}"
      PASS=$(tr -d '\n' < ${passFile})

      for i in $(seq 1 60); do
        ${pkgs.curl}/bin/curl -s -o /dev/null -u "${adminUser}:$PASS" "$BASE/_up" && break
        sleep 1
      done

      for db in _users _replicator; do
        ${pkgs.curl}/bin/curl -s -u "${adminUser}:$PASS" -X PUT "$BASE/$db" || true
      done
    '';
  };

  services.nginx.virtualHosts.${domain} = lib.nginx.mkProxy port ''
    client_max_body_size 4G;
    proxy_read_timeout 3600s;
    proxy_connect_timeout 60s;
    send_timeout 3600s;
  '';
}
