{...}: {
  services.patchouli = {
    enable = true;

    webhook = {
      enable = true;
      host = "127.0.0.1";
      port = 8788;
      path = "/patchouli";
      verboseLogging = true;
    };
  };

  services.nginx.virtualHosts."cd.zenisoft.net.ua" = {
    forceSSL = true;
    enableACME = true;

    locations."/patchouli" = {
      proxyPass = "http://127.0.0.1:8788/patchouli";

      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
      '';
    };
  };
}
