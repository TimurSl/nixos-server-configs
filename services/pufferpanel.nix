{ lib, pkgs, ... }:

let
  pufferpanel-fhs = pkgs.buildFHSEnv {
    name = "pufferpanel-fhs";

    runScript = lib.getExe pkgs.pufferpanel;

    targetPkgs = pkgs': with pkgs'; [
      icu
      openssl
      zlib
    ];
  };
in
{
  services.pufferpanel = {
    enable = true;

    package = pufferpanel-fhs;

    services.pufferpanel.extraPackages = with pkgs; [
      jdk21
      jdk17
      jdk8
      bash
      curl
      wget
      gawk
      gnutar
      gzip
      unzip
      xz
    ];

    environment = {
      PUFFER_WEB_HOST = "127.0.0.1:9875";

      PUFFER_DAEMON_SFTP_HOST = "0.0.0.0:5657";

      PUFFER_PANEL_ENABLE = "true";
      PUFFER_DAEMON_ENABLE = "true";

      PUFFER_PANEL_REGISTRATIONENABLED = "false";

      PUFFER_PANEL_SETTINGS_COMPANYNAME = "LARPD";
      PUFFER_PANEL_SETTINGS_MASTERURL = "https://puff.zenisoft.net.ua";
    };
  };

  networking.firewall.allowedTCPPorts = [
    5657
    25565
  ];

  services.nginx.virtualHosts."puff.zenisoft.net.ua" = {
      enableACME = true;
      forceSSL = true;

      locations."/" = {
        proxyPass = "http://127.0.0.1:9875";
        proxyWebsockets = true;
      };
    };
}
