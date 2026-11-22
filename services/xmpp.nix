{
  config,
  lib,
  pkgs,
  ...
}: let
  # JIDs look like user@xmpp.zenisoft.net.ua. The apex zenisoft.net.ua is hosted
  # elsewhere, so the XMPP domain lives on this subdomain (no SRV records needed).
  domain = "xmpp.zenisoft.net.ua";
  mucDomain = "conference.${domain}";
  uploadDomain = "upload.${domain}";

  # true  = anyone can sign up from their client (rate-limited per IP)
  # false = sign-up only with an invite (prosodyctl mod_invites generate ...)
  openRegistration = true;

  admins = ["melvi@${domain}"];
  contactEmail = "contact@zenisoft.net.ua";

  publicIP = "185.229.119.209";
  httpPort = 5280;
  turnPort = 3478;
  turnTlsPort = 5349;
  turnRelayMin = 49152;
  turnRelayMax = 49999;

  certDir = config.security.acme.certs.${domain}.directory;
  certGroup = "xmpp-certs";

  toLuaList = xs: "{ ${lib.concatMapStringsSep ", " (x: ''"${x}"'') xs} }";

  landingPage = pkgs.writeTextDir "index.html" ''
    <!doctype html>
    <html lang="en">
    <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <title>${domain} - XMPP</title>
      <style>
        body { font-family: system-ui, sans-serif; max-width: 40rem; margin: 3rem auto; padding: 0 1rem; line-height: 1.5; }
        code { background: #8882; padding: 0 .3em; border-radius: 4px; }
      </style>
    </head>
    <body>
      <h1>${domain}</h1>
      <p>A free XMPP (Jabber) chat server. Addresses look like <code>name@${domain}</code>.</p>
      <h2>Get an account</h2>
      <p>Install an XMPP client, pick "create account" and enter <code>${domain}</code> as the server:</p>
      <ul>
        <li>Android: Conversations, Monocles, Cheogram</li>
        <li>iOS / macOS: Monal, Siskin</li>
        <li>Desktop: Gajim, Dino</li>
      </ul>
      <h2>Services</h2>
      <ul>
        <li>Group chats: <code>${mucDomain}</code></li>
        <li>File sharing: up to 100 MB per file, kept for 1 week</li>
        <li>Audio/video calls via built-in STUN/TURN</li>
        <li>Message archive kept for 4 weeks</li>
      </ul>
      <h2>Contact</h2>
      <p>Abuse and support: <a href="mailto:${contactEmail}">${contactEmail}</a></p>
    </body>
    </html>
  '';
in {
  services.prosody = {
    enable = true;

    # Adds mod_block_registrations (community) to reserve names like admin@ / abuse@.
    # Enabled automatically by the NixOS module.
    package = pkgs.prosody.override {
      withCommunityModules = ["block_registrations"];
    };

    inherit admins;
    allowRegistration = true;

    ssl = {
      cert = "${certDir}/fullchain.pem";
      key = "${certDir}/key.pem";
    };

    # nginx terminates HTTPS and proxies to this local port.
    httpInterfaces = ["127.0.0.1" "::1"];
    httpPorts = [httpPort];
    httpsPorts = [];

    s2sSecureAuth = true;

    modules = {
      websocket = true;
      bosh = true;
      server_contact_info = true;
      watchregistrations = true;
      welcome = true;
      limits = true;
      announce = true;
      proxy65 = false; # HTTP upload covers file transfer; avoids another open port
    };

    extraModules = [
      "csi_simple"
      "turn_external"
      "invites"
      "invites_adhoc"
      "invites_register"
      "tombstones"
      "mimicking"
      "account_activity"
      "http_altconnect"
      "s2s_bidi"
    ];

    virtualHosts.zenisoft = {
      inherit domain;
      enabled = true;
      extraConfig = ''
        http_external_url = "https://${domain}/"
      '';
    };

    muc = [
      {
        domain = mucDomain;
        name = "Zenisoft group chats";
        restrictRoomCreation = "local";
        extraConfig = ''
          muc_log_expires_after = "4w"
        '';
      }
    ];

    httpFileShare = {
      domain = uploadDomain;
      # Serve uploads under the main host (https://xmpp.zenisoft.net.ua/file_share/...).
      # Routing by the upload.* Host header returned 404 behind nginx.
      http_host = domain;
      http_external_url = "https://${domain}/";
      size_limit = 100 * 1024 * 1024;
      daily_quota = 1024 * 1024 * 1024;
      global_quota = 20 * 1024 * 1024 * 1024;
      expires_after = "1 week";
    };

    # NOTE: this file goes through envsubst, so never write a literal dollar sign here.
    extraConfig = ''
      storage = "sql"
      sql = { driver = "SQLite3", database = "prosody.sqlite" }

      archive_expires_after = "4w"
      default_archive_policy = true

      trusted_proxies = { "127.0.0.1", "::1" }
      http_default_host = "${domain}"

      -- XEP-0368 direct TLS for clients on restrictive networks
      c2s_direct_tls_ports = { 5223 }

      -- Registration
      registration_invite_only = ${lib.boolToString (!openRegistration)}
      registration_throttle_max = 3
      registration_throttle_period = 3600
      block_registrations_users = { "admin", "administrator", "root", "abuse", "security", "support", "help", "info", "contact", "noreply", "no-reply", "postmaster", "hostmaster", "webmaster", "xmpp", "jabber", "prosody", "server", "system", "moderator", "official", "staff" }
      block_registrations_length_minimum = 2
      welcome_message = "Welcome to ${domain}! Need help or want to report abuse? Write to ${contactEmail}."

      contact_info = {
        abuse = { "mailto:${contactEmail}" };
        admin = ${toLuaList (map (j: "xmpp:${j}") admins ++ ["mailto:${contactEmail}"])};
        security = { "mailto:${contactEmail}" };
        support = { "mailto:${contactEmail}" };
      }

      limits = {
        c2s = { rate = "10kb/s"; burst = "2s" };
        s2sin = { rate = "30kb/s"; burst = "2s" };
      }

      -- STUN/TURN for audio/video calls (coturn below)
      turn_external_secret = "''${TURN_SECRET}"
      turn_external_host = "${domain}"
      turn_external_port = ${toString turnPort}
      turn_external_tcp = true
      turn_external_tls_port = ${toString turnTlsPort}
    '';
  };

  systemd.services.prosody = {
    after = ["acme-${domain}.service"];
    wants = ["acme-${domain}.service"];
    serviceConfig = {
      LoadCredential = ["turn-secret:${config.age.secrets."xmpp-turn-secret".path}"];
      # The rendered config in /run/prosody contains the TURN secret.
      RuntimeDirectoryMode = "0750";
    };
    # Runs in the same script as the module's envsubst call.
    preStart = lib.mkBefore ''
      TURN_SECRET="$(< "$CREDENTIALS_DIRECTORY/turn-secret")"
      export TURN_SECRET
    '';
  };

  services.coturn = {
    enable = true;
    realm = domain;
    use-auth-secret = true;
    static-auth-secret-file = config.age.secrets."xmpp-turn-secret".path;
    listening-port = turnPort;
    tls-listening-port = turnTlsPort;
    min-port = turnRelayMin;
    max-port = turnRelayMax;
    cert = "/run/credentials/coturn.service/cert.pem";
    pkey = "/run/credentials/coturn.service/key.pem";
    no-cli = true;
    extraConfig = ''
      external-ip=${publicIP}
      fingerprint
      no-multicast-peers
      no-tlsv1
      no-tlsv1_1
      user-quota=12
      total-quota=1200

      # Don't let the relay be used to reach private/internal networks
      # (localhost, wireguard, netbird, docker, ...).
      denied-peer-ip=0.0.0.0-0.255.255.255
      denied-peer-ip=10.0.0.0-10.255.255.255
      denied-peer-ip=100.64.0.0-100.127.255.255
      denied-peer-ip=127.0.0.0-127.255.255.255
      denied-peer-ip=169.254.0.0-169.254.255.255
      denied-peer-ip=172.16.0.0-172.31.255.255
      denied-peer-ip=192.0.0.0-192.0.0.255
      denied-peer-ip=192.0.2.0-192.0.2.255
      denied-peer-ip=192.88.99.0-192.88.99.255
      denied-peer-ip=192.168.0.0-192.168.255.255
      denied-peer-ip=198.18.0.0-198.19.255.255
      denied-peer-ip=198.51.100.0-198.51.100.255
      denied-peer-ip=203.0.113.0-203.0.113.255
      denied-peer-ip=240.0.0.0-255.255.255.255
      denied-peer-ip=::1
      denied-peer-ip=64:ff9b::-64:ff9b::ffff:ffff
      denied-peer-ip=::ffff:0.0.0.0-::ffff:255.255.255.255
      denied-peer-ip=100::-100::ffff:ffff:ffff:ffff
      denied-peer-ip=2001::-2001:1ff:ffff:ffff:ffff:ffff:ffff:ffff
      denied-peer-ip=2002::-2002:ffff:ffff:ffff:ffff:ffff:ffff:ffff
      denied-peer-ip=fc00::-fdff:ffff:ffff:ffff:ffff:ffff:ffff:ffff
      denied-peer-ip=fe80::-febf:ffff:ffff:ffff:ffff:ffff:ffff:ffff
    '';
  };

  # coturn runs with PrivateUsers, so hand it the cert via credentials
  # (read by systemd as root) instead of group permissions.
  systemd.services.coturn = {
    after = ["acme-${domain}.service"];
    wants = ["acme-${domain}.service"];
    serviceConfig.LoadCredential = [
      "cert.pem:${certDir}/fullchain.pem"
      "key.pem:${certDir}/key.pem"
    ];
  };

  # One cert for the XMPP domain and its components, obtained through nginx (HTTP-01).
  # prosody is a real group member (not just SupplementaryGroups on the unit)
  # so `sudo prosodyctl ...` can read the key too.
  users.groups.${certGroup}.members = [config.services.nginx.user config.services.prosody.user];
  security.acme.certs.${domain} = {
    group = certGroup;
    # prosody reloads certs on SIGHUP; coturn has no reload, so it gets restarted.
    reloadServices = ["prosody.service" "coturn.service"];
  };

  services.nginx.virtualHosts.${domain} =
    lib.recursiveUpdate (lib.nginx.mkProxy httpPort ''
      client_max_body_size 110m;
      proxy_request_buffering off;
      proxy_read_timeout 900s;
      proxy_send_timeout 900s;
    '') {
      serverAliases = [mucDomain uploadDomain];
      locations."= /" = {
        root = landingPage;
        tryFiles = "/index.html =404";
      };
    };

  age.secrets."xmpp-turn-secret" = {
    file = ../secrets/xmpp.turn-secret.age;
    owner = "turnserver";
    mode = "0400";
  };

  networking.firewall = {
    allowedTCPPorts = [
      5222 # c2s
      5223 # c2s direct TLS
      5269 # s2s
      turnPort
      turnTlsPort
    ];
    allowedUDPPorts = [turnPort turnTlsPort];
    allowedUDPPortRanges = [
      {
        from = turnRelayMin;
        to = turnRelayMax;
      }
    ];
  };
}
