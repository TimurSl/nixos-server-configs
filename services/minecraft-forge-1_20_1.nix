{
  config,
  pkgs,
  ...
}: let
  forgeVersion = "1.20.1-47.4.20";
  forgeInstaller = pkgs.fetchurl {
    url = "https://maven.minecraftforge.net/net/minecraftforge/forge/${forgeVersion}/forge-${forgeVersion}-installer.jar";
    hash = "sha256-DrzxmGCfkl4AGIQqeUc+90/aeFNPhtgvLA/bJkScH6Q=";
  };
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
in {
  services.marisaGameHost.minecraftServers.forge1201 = {
    enable = true;
    accessUsers = ["yarosh" "bearbobo"];
    allowedCommands = ["*"];
    openFirewall = true;
    port = 25565;
    dataDir = "/srv/minecraft/forge1201";

    resources = {
      memoryMax = "18G";
      cpuQuota = "600%";
    };

    backups = {
      enable = true;
      schedule = "*-*-* *:00:00";
      keepCount = 4;
      includes = ["world" "config"];
      excludes = ["cache" "tmp" "logs" "crash-reports"];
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
      jvmOpts = "-Xms14G -Xmx16G -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+UnlockExperimentalVMOptions -XX:+DisableExplicitGC -XX:+AlwaysPreTouch -XX:G1NewSizePercent=30 -XX:G1MaxNewSizePercent=40 -XX:G1ReservePercent=20 -XX:G1HeapRegionSize=32m -XX:G1ReservePercent=15 -XX:G1HeapWastePercent=5 -XX:G1MixedGCCountTarget=4 -XX:InitiatingHeapOccupancyPercent=15 -XX:G1MixedGCLiveThresholdPercent=90 -XX:G1RSetUpdatingPauseTimePercent=5 -XX:SurvivorRatio=32 -XX:+PerfDisableSharedMem -XX:MaxTenuringThreshold=1";
      serverProperties = {
        server-port = config.services.marisaGameHost.minecraftServers.forge1201.port;

        motd = "В Генсокё живём ебаный в рот";
        level-seed = "gensokyo_youkai";

        online-mode = true;
        white-list = true;
        enforce-whitelist = true;
        max-players = 10;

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
        max-build-height = 512;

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
  };
}
