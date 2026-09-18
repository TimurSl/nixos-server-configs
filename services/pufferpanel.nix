{
  lib,
  pkgs,
  ...
}: let
  pufferpanel-fhs = pkgs.buildFHSEnv {
    name = "pufferpanel-fhs";

    runScript = lib.getExe pkgs.pufferpanel;

    targetPkgs = pkgs':
      with pkgs'; [
        icu
        openssl
        zlib
      ];
  };

  javaAlias = name: jdk:
    pkgs.writeShellScriptBin name ''
      exec ${jdk}/bin/java "$@"
    '';

  javaAliases = [
    (javaAlias "java8" pkgs.jdk8)
    (javaAlias "java17" pkgs.jdk17)
    (javaAlias "java21" pkgs.jdk21)
  ];
in {
  services.pufferpanel = {
    enable = true;
    package = pufferpanel-fhs;

    extraPackages =
      (with pkgs; [
        jdk8
        jdk17
        jdk21

        bash
        curl
        wget
        gawk
        gnutar
        gzip
        unzip
        xz
        steamcmd
      ])
      ++ javaAliases;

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

  systemd.services.pufferpanel.serviceConfig.ExecPaths = [
    "/var/lib/pufferpanel/servers"
  ];

  networking.firewall.allowedTCPPorts = [
    5657
    25565
    7777
  ];
  networking.firewall.allowedUDPPorts = [
    27015
    27016
    27690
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
