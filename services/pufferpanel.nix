{
  lib,
  pkgs,
  ...
}: let
  steamcmdRuntime = pkgs.writeShellScriptBin "steamcmd" ''
    set -euo pipefail

    root="''${PUFFER_STEAMCMD_HOME:-/var/lib/pufferpanel/steamcmd}"
    mkdir -p "$root"
    exec 9>"$root/.lock"
    ${pkgs.util-linux}/bin/flock 9

    if [ ! -x "$root/steamcmd.sh" ]; then
      tmp="$root/.steamcmd_linux.tar.gz.tmp"

      ${pkgs.curl}/bin/curl \
        -fL \
        --retry 5 \
        --retry-all-errors \
        --connect-timeout 15 \
        -o "$tmp" \
        "https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz"

      ${pkgs.gnutar}/bin/tar -xzf "$tmp" -C "$root"
      rm -f "$tmp"

      chmod 755 "$root/steamcmd.sh"
    fi

    export HOME="$root/home"
    mkdir -p "$HOME"

    cd "$root"
    exec "$root/steamcmd.sh" "$@"
  '';

  # Don't Starve Together (and other Debian-built servers) look for
  # libcurl-gnutls.so.4, which nixpkgs ships as libcurl.so.4
  libcurlGnutlsCompat = pkgs.runCommand "libcurl-gnutls-compat" {} ''
    mkdir -p $out/lib
    ln -s ${pkgs.curlWithGnuTls.out}/lib/libcurl.so.4 $out/lib/libcurl-gnutls.so.4
  '';

  pufferpanel-fhs = pkgs.buildFHSEnv {
    name = "pufferpanel-fhs";

    runScript = lib.getExe pkgs.pufferpanel;

    multiArch = true;
    includeClosures = true;

    targetPkgs = pkgs':
      with pkgs'; [
        bash
        coreutils
        glibc_multi.bin

        icu
        openssl
        zlib

        # Don't Starve Together
        curlWithGnuTls
        libcurlGnutlsCompat
      ];

    multiPkgs = pkgs':
      with pkgs'; [
        glibc
        libxcrypt
        zlib
        stdenv.cc.cc.lib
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
      ])
      ++ javaAliases
      ++ [
        steamcmdRuntime
      ];

    environment = {
      PUFFER_WEB_HOST = "127.0.0.1:9875";
      PUFFER_DAEMON_SFTP_HOST = "0.0.0.0:5657";

      PUFFER_PANEL_ENABLE = "true";
      PUFFER_DAEMON_ENABLE = "true";
      PUFFER_PANEL_REGISTRATIONENABLED = "false";

      PUFFER_PANEL_SETTINGS_COMPANYNAME = "LARPD";
      PUFFER_PANEL_SETTINGS_MASTERURL = "https://puff.zenisoft.net.ua";

      PUFFER_STEAMCMD_HOME = "/var/lib/pufferpanel/steamcmd";
    };
  };

  users.users.pufferpanel = {
    isSystemUser = true;
    group = "pufferpanel";
  };
  users.groups.pufferpanel = {};

  systemd.services.pufferpanel.serviceConfig = {
    # DynamicUser makes systemd force RestrictSUIDSGID, whose seccomp filter
    # blocks openat2, so run as a fixed system user instead
    DynamicUser = lib.mkForce false;
    User = "pufferpanel";
    Group = "pufferpanel";
    # the hardening DynamicUser turned on, except RestrictSUIDSGID
    ProtectSystem = "strict";
    PrivateTmp = true;
    RemoveIPC = true;
    NoNewPrivileges = true;

    ExecPaths = [
      "/var/lib/pufferpanel/servers"
      "/var/lib/pufferpanel/binaries"
      "/var/lib/pufferpanel/steamcmd"
    ];
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/pufferpanel/steamcmd 0755 pufferpanel pufferpanel -"
    # keep everything owned by pufferpanel (fixes leftovers from DynamicUser)
    "Z /var/lib/pufferpanel - pufferpanel pufferpanel -"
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

    # Don't Starve Together: game, Steam master server, Steam auth
    10999
    27018
    8768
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
