{...}: {
  services.flake-cd = {
    enable = true;

    webhook = {
      enable = true;
      host = "127.0.0.1";
      port = 8787;
      path = "/flake-cd";
      verboseLogging = true;
    };
  };

  services.nginx.virtualHosts."cd.zenisoft.net.ua" = {
    forceSSL = true;
    enableACME = true;

    locations."/flake-cd" = {
      proxyPass = "http://127.0.0.1:8787/flake-cd";

      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
      '';
    };

    locations."/patchouli" = {
      proxyPass = "http://127.0.0.1:8788/patchouli";

      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
      '';
    };
  };
}
