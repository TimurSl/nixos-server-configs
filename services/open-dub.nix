{...}: {
  # Public player endpoint for Open Dub. The actual runtime, Workshop packs,
  # recordings, and host admin UI stay on the desktop at 10.77.0.3.
  # Traffic to the desktop crosses the existing WireGuard tunnel (wg0).
  services.nginx.virtualHosts."dub.zenisoft.net.ua" = {
    forceSSL = true;
    enableACME = true;

    # The host/admin UI must only be used directly on the desktop.
    # Keep a second server-side boundary so invitation links can safely be public.
    locations."~ ^/(?:admin(?:/|$)|admin\\.html$|api/admin(?:/|$))" = {
      extraConfig = ''
        return 403;
      '';
    };

    locations."/" = {
      proxyPass = "http://10.77.0.3:7373";
      proxyWebsockets = true;
      recommendedProxySettings = false;

      extraConfig = ''
        # Preserve the public origin expected by the runtime while connecting
        # to the desktop over HTTPS.
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;

        # The upstream HTTPS hop is already carried inside authenticated,
        # encrypted WireGuard. The desktop may therefore use its private/local
        # TLS certificate without copying its CA into the VPS configuration.
        proxy_ssl_server_name on;
        proxy_ssl_name desktop-dub.internal;
        proxy_ssl_verify off;

        # Recording uploads and long-lived room/WebSocket connections should
        # not be constrained by nginx's small defaults.
        client_max_body_size 32m;
        proxy_request_buffering off;
        proxy_buffering off;
        proxy_read_timeout 1h;
        proxy_send_timeout 1h;
      '';
    };
  };
}
