{
  config,
  pkgs,
  ...
}: let
  packVersion = "0.13.6";
  forgeVersion = "1.20.1-47.4.13";
  dataDir = "/srv/minecraft/tfg-modern";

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
    runtimeInputs = [pkgs.jdk17_headless];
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

    if [ ! -r /srv/files/server-icon.png ]; then
      echo "Missing readable /srv/files/server-icon.png" >&2
      exit 1
    fi
    cp /srv/files/server-icon.png ${dataDir}/server-icon.png

    chown -R --reference=${dataDir} ${dataDir}/mods ${dataDir}/config ${dataDir}/defaultconfigs ${dataDir}/kubejs ${dataDir}/tacz ${dataDir}/server-icon.png
    find ${dataDir}/config ${dataDir}/defaultconfigs ${dataDir}/kubejs ${dataDir}/tacz -type d -exec chmod u+rwx,g+rwx {} +
    find ${dataDir}/config ${dataDir}/defaultconfigs ${dataDir}/kubejs ${dataDir}/tacz -type f -exec chmod u+rw,g+rw {} +
    chmod u+rw,g+rw ${dataDir}/server-icon.png
  '';
in {
  systemd.tmpfiles.rules = [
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
      enable = true;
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
        level-type = "minecraft:normal";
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
}
