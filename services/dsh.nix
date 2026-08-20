{
  dsh-flakes,
  pkgs,
  ...
}: {
  # The application, user, state directories, systemd unit, and runtime
  # hardening come from the standalone dsh-flakes NixOS module. The upstream
  # web runner intentionally binds only to loopback.
  #
  # The WireGuard-only edge below is intentionally promoted into DSH's
  # local-privileged allowlist by the local package patch and
  # DSH_LOCAL_TRUSTED_HOSTS, while the upstream service remains loopback-bound.
  # The application trusts the proxy authority; the firewall limits that
  # authority to every client arriving on the 10.77.0.0/24 WireGuard subnet.
  services.deepseek-harness = {
    enable = true;
    package = dsh-flakes.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (oldAttrs: {
      patches = (oldAttrs.patches or []) ++ [../patches/dsh-10-77-local-privileged-hosts.patch];
    });
    host = "127.0.0.1";
    extraEnvironment = {
      DSH_LOCAL_TRUSTED_HOSTS = "10.77.0.1:3080";
      WEB_SETTINGS_NAMESPACES = "*";
    };
    trustedHosts = ["10.77.0.1:3080"];
  };

  # pnpm resolves git-hosted plugin dependencies by spawning the external
  # git executable. Extend, rather than replace, the module-provided PATH.
  # dsh-palate itself must be installed from a built tarball/local checkout:
  # its Git package points at lib/index.js but has no prepare hook to create it.
  systemd.services.deepseek-harness.path = [pkgs.git];

  # Keep a remote UI reachable through the WireGuard address. The upstream
  # service remains loopback-only; this proxy preserves the private authority
  # used by both DSH trust fences and supports WebSockets/SSE.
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
