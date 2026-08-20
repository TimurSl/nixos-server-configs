{
  config,
  lib,
  ...
}: {
  # The application, user, state directories, systemd unit, and runtime
  # hardening come from the standalone dsh-flakes NixOS module. This file keeps
  # only server-specific settings and the existing Nginx edge.
  services.deepseek-harness = {
    enable = true;
    trustedHosts = ["dsh.zenisoft.net.ua"];
  };

  # Preserve the existing Nginx Basic Auth secret and TLS reverse proxy.
  age.secrets."dsh-auth" = {
    file = ../secrets/dsh-auth.age;
    owner = "nginx";
    group = "nginx";
    mode = "0400";
  };

  services.nginx.virtualHosts."dsh.zenisoft.net.ua" = lib.recursiveUpdate (lib.nginx.mkProxy 3080 "") {
    basicAuthFile = config.age.secrets."dsh-auth".path;
  };
}
