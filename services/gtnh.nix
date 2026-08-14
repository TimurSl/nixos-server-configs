{
  config,
  lib,
  mdgh,
  pkgs,
  ...
}: let
  dataDir = "/srv/minecraft/gtnh";
  iconsDir = "${dataDir}-icons";

  motds = [
    "Генсокё принимает только тех, кто не боится GregTech"
    "Рейму благословила первый LV кабель"
    "Мариса уже одолжила ваш вольтметр"
    "Пачули изучает квестбук как древний фолиант"
    "Сакуя остановила время, чтобы собрать мультиблок"
    "Чирно считает, что RF сильнее всего на свете"
    "Ая принесла новости о новой линии питания"
    "Юкари открыла проход прямо к следующей эпохе"
    "Сувако освятила водяной насос и чанки"
    "Койши нашла вашу базу раньше, чем вы нашли медь"
    "Тенши проверяет, выдержит ли небо HV-станцию"
    "Ночью даже каппы собирают конвейеры тише"
    "Фейри снова спорят с автоматизацией"
    "Никто не видел, куда делся редстоун-буфер"
    "Это место безопасно ровно до первого инцидента"
    "В Генсокё каждый рецепт требует три страницы"
    "Луна над храмом светит лучше любой лампы"
    "Туман над квестовой линией выглядит подозрительно знакомо"
    "Если слышен смех, рядом уже ходит ёкай и кабель"
    "Сердце храма спокойно, пока Мариса не нашла хранилище"
    "Библиотека закрывается только для тех, кто шумит и спешит"
    "Цветы распускаются даже возле доменных печей"
    "Надоедливые инциденты входят в расписание вместе с вайпами"
    "Сегодняшний инцидент начнется после запуска новой машины"
    "Ветер над Генсокё меняет курс и направление труб"
    "Храм Рейму держится на молитвах, упрямстве и меди"
    "Легенды здесь обновляются быстрее, чем схемы питания"
    "Танец лунного света продолжается до утра и до следующего тира"
    "Стрелы, талисманы, кабели и немного хаоса"
    "Добро пожаловать в эпоху, где ёкаи и инженеры делят один мир"
    "Сначала квестбук, потом инцидент"
    "GTNH в Генсокё: страдание, прогресс и очень много проводки"
  ];

  motdFile = pkgs.writeText "gtnh-motds.txt" (lib.concatStringsSep "\n" motds + "\n");

  rotateBranding = pkgs.writeShellApplication {
    name = "rotate-gtnh-branding";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.gnugrep
      pkgs.gnused
    ];
    text = ''
      set -euo pipefail

      motd="$(shuf -n 1 ${motdFile})"
      if [ -z "$motd" ]; then
        echo "Missing MOTD in ${motdFile}" >&2
        exit 1
      fi

      if [ ! -f server.properties ]; then
        echo "Missing server.properties in ${dataDir}" >&2
        exit 1
      fi

      escaped_motd="$(printf '%s\n' "$motd" | sed 's/[\/&]/\\&/g')"
      if grep -q '^motd=' server.properties; then
        sed -i "s/^motd=.*/motd=$escaped_motd/" server.properties
      else
        printf '\nmotd=%s\n' "$motd" >> server.properties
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
        enable = true;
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

          motd = "MelviCraft: New Sosed Sverhu";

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
    "${rotateBranding}/bin/rotate-gtnh-branding"
  ];
}
