{
  config,
  lib,
  ...
}: {
  services.beszel.hub.enable = true;
  services.beszel.hub.port = 3002;
  services.beszel.hub.environment.APP_URL = "https://mon.zenisoft.net.ua";
  services.beszel.agent = {
    enable = true;
    openFirewall = true;
    environment = {
      PORT = "45876";
      KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE5t2xCGjHtNTKUOegApIM9fLpMPFvkAiCqBa0d4eP+W";
    };
  };

  services.nginx = {
    virtualHosts = {
      "mon.zenisoft.net.ua" = lib.recursiveUpdate (lib.nginx.mkProxy 3002 "") {
        locations."/".proxyWebsockets = true;
      };
    };
  };
}
