{
  config,
  lib,
  pkgs,
  ...
}: let
  packVersion = "0.13.6";
  forgeVersion = "1.20.1-47.4.13";
  dataDir = "/srv/minecraft/tfg-modern";
  iconsDir = "${dataDir}-icons";

  motds = [
    "Генсокийская дрочка ТФГ"
    "Я все равно знаю что это никто не читает"
    "Арирал сиске"
    "Светлана пойдем на скамейку"
    "ГТНХ Поставьте"
    "Махито любит ГТНХ больше чем свою родную мать"
    "СОЛЬ"
    "В генсокё живем ебаный рот"
    "Каппы инженеры Генсокё"
    "Капитан Тимо на посту!"
    "РЫБА НЕ МЯСО"
    "Когда нибудь и НекоМоки зайдет на сервер..."
    "НЕ ХВАТАЕТ МАНЫ!"
    "Мукью!"
    "FUNKY!"
    "Мариса опять украла все редстоуны"
    "Рейму требует дань железом"
    "Пачули не хватает кислорода в шахте"
    "Юкари открыла разлом прямо в доменной печи"
    "Сакуя остановила тикрейт"
    "Чирно посчитала пар до девяти"
    "Койши уже была у тебя на базе"
    "Сувако благословила этот чанкер"
    "Тенши уронила небо на карьер"
    "Ая принесла новости быстрее сервера"
  ];

  motdFile = pkgs.writeText "tfg-modern-motds.txt" (lib.concatStringsSep "\n" motds + "\n");

  packSrc = pkgs.fetchFromGitHub {
    owner = "TerraFirmaGreg-Team";
    repo = "Modpack-Modern";
    rev = packVersion;
    hash = "sha256-QyFe+BfgZaZda4S5/RISHCA7dTsWk/ePe5jdY+bZTRs=";
  };

  lock = builtins.fromJSON (builtins.readFile "${packSrc}/pakku-lock.json");

  forgeInstaller = pkgs.fetchurl {
    url = "https://maven.minecraftforge.net/net/minecraftforge/forge/${forgeVersion}/forge-${forgeVersion}-installer.jar";
    hash = "sha256-zOPEflMqsZRCQ1rYyBfvTJp26hzemAL83rm/+eOegok=";
  };

  hashForFile = file: let
    hashes = file.hashes or {};
    hashAlgo =
      if hashes ? sha512
      then "sha512"
      else if hashes ? sha256
      then "sha256"
      else "sha1";
  in
    builtins.convertHash {
      inherit hashAlgo;
      hash = hashes.${hashAlgo};
      toHashFormat = "sri";
    };

  fetchMod = file:
    pkgs.fetchurl {
      name = file.file_name;
      url = builtins.replaceStrings [" " "[" "]"] ["%20" "%5B" "%5D"] file.url;
      hash = hashForFile file;
    };

  preferredFile = files: let
    modrinthFiles = builtins.filter (file: file.type == "modrinth") files;
    curseforgeFiles = builtins.filter (file: file.type == "curseforge") files;
  in
    if modrinthFiles != []
    then builtins.head modrinthFiles
    else if curseforgeFiles != []
    then builtins.head curseforgeFiles
    else builtins.head files;

  isServerMod = project:
    project.type
    == "MOD"
    && (project.side or "BOTH") != "CLIENT"
    && (project.export or true)
    && project.files != [];

  serverMods =
    map (project: preferredFile project.files)
    (builtins.filter isServerMod lock.projects);

  modFarm = pkgs.linkFarm "terrafirmagreg-modern-${packVersion}-mods" (
    map (file: {
      name = file.file_name;
      path = fetchMod file;
    })
    serverMods
  );

  forgeServer = pkgs.writeShellApplication {
    name = "minecraft-server";
    runtimeInputs = [pkgs.jdk21_headless];
    text = ''
      forge_args="libraries/net/minecraftforge/forge/${forgeVersion}/unix_args.txt"

      if [ ! -f "$forge_args" ]; then
        java -jar ${forgeInstaller} --installServer
      fi

      exec java "$@" @"$forge_args" nogui
    '';
  };

  syncPack = pkgs.writeShellScript "sync-terrafirmagreg-modern" ''
    set -euo pipefail
    shopt -s nullglob

    install -d ${dataDir}/mods
    find ${dataDir}/mods -type l -delete
    for mod in ${modFarm}/*.jar; do
      ln -s "$mod" "${dataDir}/mods/$(basename "$mod")"
    done

    telegram_bridge_mods=(
      /srv/minecraft/forge1201/mods/*[Tt]elegram*.jar
      /srv/minecraft/forge1201/mods/*[Tt][Gg]*[Bb]ridge*.jar
    )
    if [ ''${#telegram_bridge_mods[@]} -eq 0 ]; then
      echo "Missing Telegram Bridge mod in /srv/minecraft/forge1201/mods" >&2
      exit 1
    fi
    for mod in "''${telegram_bridge_mods[@]}"; do
      cp -f "$mod" "${dataDir}/mods/$(basename "$mod")"
    done

    for dir in config defaultconfigs kubejs tacz; do
      if [ -d "${packSrc}/$dir" ]; then
        rm -rf "${dataDir}/$dir"
        cp -R "${packSrc}/$dir" "${dataDir}/$dir"
      fi
    done

    telegram_bridge_config_source=""
    for source_dir in /srv/minecraft/neoforge1211/config /srv/minecraft/forge1211/config; do
      if [ -d "$source_dir" ]; then
        telegram_bridge_configs=(
          "$source_dir"/*[Tt]elegram*
          "$source_dir"/*[Tt][Gg]*[Bb]ridge*
        )
        if [ ''${#telegram_bridge_configs[@]} -gt 0 ]; then
          telegram_bridge_config_source="$source_dir"
          break
        fi
      fi
    done

    if [ -z "$telegram_bridge_config_source" ]; then
      echo "Missing Telegram Bridge config in /srv/minecraft/neoforge1211/config or /srv/minecraft/forge1211/config" >&2
      exit 1
    fi

    telegram_bridge_configs=(
      "$telegram_bridge_config_source"/*[Tt]elegram*
      "$telegram_bridge_config_source"/*[Tt][Gg]*[Bb]ridge*
    )
    for item in "''${telegram_bridge_configs[@]}"; do
      cp -R "$item" "${dataDir}/config/"
    done

    chown -R --reference=${dataDir} ${dataDir}/mods ${dataDir}/config ${dataDir}/defaultconfigs ${dataDir}/kubejs ${dataDir}/tacz
    find ${dataDir}/config ${dataDir}/defaultconfigs ${dataDir}/kubejs ${dataDir}/tacz -type d -exec chmod u+rwx,g+rwx {} +
    find ${dataDir}/config ${dataDir}/defaultconfigs ${dataDir}/kubejs ${dataDir}/tacz -type f -exec chmod u+rw,g+rw {} +
  '';

  rotateBranding = pkgs.writeShellApplication {
    name = "rotate-tfg-modern-branding";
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
  systemd.tmpfiles.rules = [
    "d ${iconsDir} 2770 minecraft mdgh-server-tfg-modern - -"
    "R /srv/minecraft/forge1211/backups - - - - -"
    "R /srv/minecraft/forge1211/logs - - - - -"
    "R /srv/minecraft/forge1211/crash-reports - - - - -"
    "R /srv/minecraft/forge1211/cache - - - - -"
    "R /srv/minecraft/forge1211/tmp - - - - -"
    "r /srv/minecraft/forge1211/*.tmp - - - - -"
  ];

  services.marisaGameHost.minecraftServers.tfg-modern = {
    enable = true;
    accessUsers = ["yarosh" "bearbobo"];
    allowedCommands = ["*"];
    openFirewall = true;
    port = 25565;
    inherit dataDir;

    resources = {
      memoryMax = "24G";
      cpuQuota = "600%";
      tasksMax = "infinity";
    };

    backups = {
      enable = false;
      schedule = "*-*-* *:00:00";
      keepCount = 5;
      includes = ["world" "config" "defaultconfigs" "kubejs" "server.properties" "whitelist.json" "ops.json"];
      excludes = ["logs" "crash-reports" "cache" "tmp" "backups" "*.tmp"];
      stopServer = false;
    };

    ftp = {
      enable = true;
      path = "srv/minecraft";
      users = null;
      managePermissions = true;
      mode = "2770";
    };

    settings = {
      package = forgeServer;
      jvmOpts = "-Xms16G -Xmx24G -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+UnlockExperimentalVMOptions -XX:+DisableExplicitGC -XX:+AlwaysPreTouch -XX:G1NewSizePercent=30 -XX:G1MaxNewSizePercent=40 -XX:G1ReservePercent=15 -XX:G1HeapWastePercent=5 -XX:G1MixedGCCountTarget=4 -XX:InitiatingHeapOccupancyPercent=15 -XX:G1MixedGCLiveThresholdPercent=90 -XX:G1RSetUpdatingPauseTimePercent=5 -XX:SurvivorRatio=32 -XX:+PerfDisableSharedMem -XX:MaxTenuringThreshold=1";
      serverProperties = {
        server-port = config.services.marisaGameHost.minecraftServers.tfg-modern.port;

        motd = "Современная Генсокийская Дрочка ГНТХ";
        level-seed = "";

        online-mode = true;
        white-list = true;
        enforce-whitelist = true;
        max-players = 17;

        difficulty = "hard";
        hardcore = false;
        gamemode = "survival";
        force-gamemode = false;

        allow-flight = true;
        allow-nether = true;
        pvp = true;
        enable-command-block = false;

        spawn-protection = 0;
        view-distance = 8;
        simulation-distance = 6;

        level-name = "world";
        level-type = "tfc:overworld";
        generate-structures = true;

        spawn-monsters = true;
        spawn-animals = true;
        spawn-npcs = true;

        op-permission-level = 4;
        function-permission-level = 2;

        max-tick-time = 60000;

        enable-query = false;
        enable-rcon = false;
      };
    };

    extraServiceConfig.ExecStartPre = [
      "+${pkgs.bash}/bin/bash ${syncPack}"
    ];
  };

  systemd.services."minecraft-server-tfg-modern".serviceConfig.ExecStartPre = lib.mkAfter [
    "${rotateBranding}/bin/rotate-tfg-modern-branding"
  ];

  systemd.services.restart-tfg-modern = {
    description = "Restart TerraFirmaGreg Modern Minecraft server";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.systemd}/bin/systemctl restart minecraft-server-tfg-modern.service";
    };
  };

  systemd.timers.restart-tfg-modern = {
    description = "Daily TerraFirmaGreg Modern Minecraft server restart";
    wantedBy = ["timers.target"];
    timerConfig = {
      OnCalendar = "*-*-* 04:00:00";
      Persistent = true;
      Unit = "restart-tfg-modern.service";
    };
  };
}
