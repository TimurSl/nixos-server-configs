{
  config,
  pkgs,
  ...
}: let
  neoforgeVersion = "21.1.236";

  neoforgeInstaller = pkgs.fetchurl {
    url = "https://maven.neoforged.net/releases/net/neoforged/neoforge/${neoforgeVersion}/neoforge-${neoforgeVersion}-installer.jar";
    hash = "1kx5ylkv0cz8ap52g7j3dpxbgipmqvz1cwk179hw3nkpcm9r30yj";
  };

  neoforgeServer = pkgs.writeShellApplication {
    name = "minecraft-server";
    runtimeInputs = [pkgs.jdk21_headless];

    text = ''
      neoforge_args="libraries/net/neoforged/neoforge/${neoforgeVersion}/unix_args.txt"

      if [ ! -f "$neoforge_args" ]; then
        java -jar ${neoforgeInstaller} --installServer
      fi

      exec java "$@" @"$neoforge_args" nogui
    '';
  };
in {
  services.marisaGameHost.minecraftServers.forge1211 = {
    enable = true;
    accessUsers = ["yarosh" "bearbobo"];
    allowedCommands = ["*"];
    openFirewall = true;
    port = 25565;
    dataDir = "/srv/minecraft/forge1211";

    resources = {
      memoryMax = "infinity";
      cpuQuota = "infinity";
      tasksMax = "infinity";
    };

    backups = {
      enable = true;
      schedule = "*-*-* *:00:00";
      keepCount = 24;
      includes = ["world"];
      excludes = [];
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
      package = neoforgeServer;

      jvmOpts = "-Xms32G -Xmx42G -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+UnlockExperimentalVMOptions -XX:+DisableExplicitGC -XX:+AlwaysPreTouch -XX:G1NewSizePercent=30 -XX:G1MaxNewSizePercent=40 -XX:G1ReservePercent=15 -XX:G1HeapWastePercent=5 -XX:G1MixedGCCountTarget=4 -XX:InitiatingHeapOccupancyPercent=15 -XX:G1MixedGCLiveThresholdPercent=90 -XX:G1RSetUpdatingPauseTimePercent=5 -XX:SurvivorRatio=32 -XX:+PerfDisableSharedMem -XX:MaxTenuringThreshold=1";

      serverProperties = {
        accepts-transfers = false;
        broadcast-console-to-ops = true;
        broadcast-rcon-to-ops = true;
        bug-report-link = "";
        enable-jmx-monitoring = false;
        enable-status = true;
        enforce-secure-profile = true;
        entity-broadcast-range-percentage = 100;
        generator-settings = "{}";
        hide-online-players = false;
        initial-disabled-packs = "";
        initial-enabled-packs = "vanilla";
        log-ips = true;
        max-chained-neighbor-updates = 1000000;
        max-world-size = 29999984;
        network-compression-threshold = 256;
        player-idle-timeout = 0;
        prevent-proxy-connections = false;
        "query.port" = 25565;
        rate-limit = 0;
        "rcon.password" = "";
        "rcon.port" = 25575;
        region-file-compression = "deflate";
        require-resource-pack = false;
        resource-pack = "";
        resource-pack-id = "";
        resource-pack-prompt = "";
        resource-pack-sha1 = "";
        server-ip = "";
        server-port = config.services.marisaGameHost.minecraftServers.forge1211.port;
        sync-chunk-writes = true;
        text-filtering-config = "";
        use-native-transport = true;

        motd = "Воздушная инженерия Генсокё";
        level-seed = "";

        online-mode = true;
        white-list = true;
        enforce-whitelist = false;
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
        view-distance = 10;
        simulation-distance = 10;

        level-name = "world";
        level-type = "sky_archipelago:sky_islands";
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
  };
}
