{
  config,
  lib,
  mdgh,
  pkgs,
  ...
}: let
  dataDir = "/srv/minecraft/gtnh";
  iconsDir = "${dataDir}-icons";

  rotateServerIcon = pkgs.writeShellApplication {
    name = "rotate-gtnh-server-icon";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
    ];
    text = ''
      set -euo pipefail

      if [ ! -f server.properties ]; then
        echo "Missing server.properties in ${dataDir}" >&2
        exit 1
      fi

      mapfile -d "" icons < <(find ${iconsDir} -maxdepth 1 -type f -iname '*.png' -readable -print0)
      if [ "''${#icons[@]}" -eq 0 ]; then
        echo "Missing readable PNG server icons in ${iconsDir}" >&2
        exit 1
      fi

      icon_index="$(shuf -i "0-$((''${#icons[@]} - 1))" -n 1)"
      cp "''${icons[$icon_index]}" server-icon.png
      chmod u+rw,g+rw server-icon.png
    '';
  };
in {
  age.secrets."mc-yarosh-pass" = {
    file = ../secrets/mc.yarosh.pass.age;
    owner = "root";
    mode = "0400";
  };
  age.secrets."mc-bear-pass" = {
    file = ../secrets/mc.bear.pass.age;
    owner = "root";
    mode = "0400";
  };

  services.marisaGameHost = {
    users.yarosh.hashedPasswordFile = config.age.secrets."mc-yarosh-pass".path;
    users.bearbobo.hashedPasswordFile = config.age.secrets."mc-bear-pass".path;

    minecraft.eula = true;
    minecraftServers.gtnh = {
      enable = true;
      accessUsers = ["yarosh" "bearbobo"];
      allowedCommands = ["*"];
      blockedCommands = [];
      openFirewall = true;
      port = 25565;
      inherit dataDir;

      resources = {
        memoryMax = "8G";
        cpuQuota = "400%";
      };
      backups = {
        enable = false;
        schedule = "*-*-* *:00:00";
        stopServer = false;
        keepCount = 3;
        includes = ["World" "server.properties"];
        excludes = ["logs" "*.tmp" "backups"];
      };

      settings = {
        package = mdgh.packages.${pkgs.stdenv.hostPlatform.system}.gtnh-forge-1_7_10;
        jvmOpts = "-Xms6G -Xmx8G -Dfml.queryResult=confirm";
        environment.GTNH_FORGE_JAR = "forge-1.7.10-10.13.4.1614-1.7.10-universal.jar";
        serverProperties = {
          server-port = config.services.marisaGameHost.minecraftServers.gtnh.port;

          motd = "MelviCraft: New Neighbor Upstairs";

          online-mode = true;
          white-list = true;
          max-players = 5;

          difficulty = 3;
          hardcore = false;
          gamemode = 0;
          force-gamemode = false;

          allow-flight = true;
          allow-nether = true;
          pvp = true;
          enable-command-block = true;

          spawn-protection = 1;
          view-distance = 8;
          max-build-height = 256;

          level-name = "World";
          level-type = "rwg";
          generate-structures = true;

          spawn-monsters = true;
          spawn-animals = true;
          spawn-npcs = true;

          op-permission-level = 4;

          pause-when-empty-seconds = 60;

          max-tick-time = 0;

          enable-query = false;
          enable-rcon = false;
        };
      };

      extraServiceConfig = {
        ExecStartPre = [
          "+${pkgs.bash}/bin/bash -c 'mkdir -p /run/marisa-game-host && chown --reference=. /run/marisa-game-host && chmod 755 /run/marisa-game-host && ( [ ! -e /run/marisa-game-host/minecraft-gtnh.stdin ] || chown --reference=. /run/marisa-game-host/minecraft-gtnh.stdin )'"
          "+${pkgs.bash}/bin/bash -c 'shopt -s dotglob nullglob; for item in logs config mods mods/OpenSecurity crash-reports; do if [ -L \"$item\" ]; then target=$(readlink \"$item\"); rm \"$item\"; mkdir -p \"$item\"; for f in \"$target\"/*; do ln -s \"$f\" \"$item\"/; done; fi; done; mkdir -p logs config mods/OpenSecurity/sounds/alarms crash-reports; touch minetweaker.log; chown -R --reference=. logs config mods crash-reports minetweaker.log; chmod -R u+w logs config mods crash-reports minetweaker.log'"
        ];
      };
    };
  };

  systemd.tmpfiles.rules = [
    "d ${iconsDir} 2770 minecraft mdgh-server-gtnh - -"
  ];

  systemd.services."minecraft-server-gtnh".serviceConfig.ExecStartPre = lib.mkAfter [
    "${rotateServerIcon}/bin/rotate-gtnh-server-icon"
  ];
}
