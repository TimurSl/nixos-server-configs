{pkgs, ...}: {
  # The application, user, state directories, systemd unit, and runtime
  # hardening come from the standalone dsh-flakes NixOS module. The upstream
  # web runner intentionally binds only to loopback; the WireGuard-only edge
  # below provides the private address without exposing DSH directly.
  services.deepseek-harness = {
    enable = true;
    host = "127.0.0.1";
    trustedHosts = ["10.77.0.1:3080"];
  };

  # pnpm resolves git-hosted plugin dependencies by spawning the external
  # git executable. Extend, rather than replace, the module-provided PATH.
  # dsh-palate itself must be installed from a built tarball/local checkout:
  # its Git package points at lib/index.js but has no prepare hook to create it.
  systemd.services.deepseek-harness.path = [pkgs.git];

  # Keep the UI reachable only through the WireGuard address. The upstream
  # service remains loopback-only, while this proxy preserves the authority
  # used by the browser trust fence and supports WebSockets/SSE.
  systemd.services.nginx = {
    wants = ["wireguard-wg0.service"];
    after = ["wireguard-wg0.service"];
  };

  services.nginx.virtualHosts."10.77.0.1" = {
    listen = [
      {
        addr = "10.77.0.1";
        port = 3080;
      }
    ];
    locations."/" = {
      proxyPass = "http://127.0.0.1:3080";
      proxyWebsockets = true;
      recommendedProxySettings = false;
      extraConfig = ''
        if ($http_host != "10.77.0.1:3080") { return 421; }
        proxy_set_header Host 10.77.0.1:3080;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_buffering off;
      '';
    };
  };
}
