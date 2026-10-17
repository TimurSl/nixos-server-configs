{config, ...}: let
  vpnAddress = "10.77.0.1";
  vpnPort = 38430;
in {
  # Paperclip's embedded PostgreSQL, workspace files and signing keys live here.
  systemd.tmpfiles.rules = ["d /var/lib/paperclip 0700 root root -"];

  age.secrets."paperclip-env" = {
    file = ../secrets/paperclip.env.age;
    owner = "root";
    mode = "0400";
  };

  virtualisation.oci-containers.backend = "docker";
  virtualisation.oci-containers.containers.paperclip = {
    # Pinned stable GHCR image (linux/amd64); update the digest deliberately.
    image = "ghcr.io/paperclipai/paperclip@sha256:1661b3dd3fdf7a9b59542d1ced464c3faf9dc8309798b4d15a9923ed32795307";
    ports = ["127.0.0.1:13100:3100"];
    volumes = ["/var/lib/paperclip:/paperclip"];
    environmentFiles = [config.age.secrets."paperclip-env".path];
    environment = {
      HOST = "0.0.0.0";
      PAPERCLIP_HOME = "/paperclip";
      PAPERCLIP_DEPLOYMENT_MODE = "authenticated";
      PAPERCLIP_DEPLOYMENT_EXPOSURE = "private";
      PAPERCLIP_PUBLIC_URL = "http://${vpnAddress}:${toString vpnPort}";
    };
    extraOptions = ["--pids-limit=2048" "--stop-timeout=90"];
  };

  # Only WireGuard clients can reach this endpoint; the container is loopback-only.
  services.nginx.virtualHosts."paperclip-vpn" = {
    listen = [
      {
        addr = vpnAddress;
        port = vpnPort;
      }
    ];
    extraConfig = ''
      if ($http_host != "${vpnAddress}:${toString vpnPort}") { return 421; }
    '';
    locations."/" = {
      proxyPass = "http://127.0.0.1:13100";
      proxyWebsockets = true;
      # The global recommended headers use $host (which strips :port).
      recommendedProxySettings = false;
      extraConfig = ''
        proxy_set_header Host ${vpnAddress}:${toString vpnPort};
        proxy_set_header X-Forwarded-Host ${vpnAddress}:${toString vpnPort};
        proxy_set_header X-Forwarded-Proto http;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_buffering off;
      '';
    };
  };
  systemd.services.nginx = {
    wants = ["wireguard-wg0.service"];
    after = ["wireguard-wg0.service"];
  };
}
