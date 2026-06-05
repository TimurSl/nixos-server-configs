{
  config,
  lib,
  mdgh,
  pkgs,
  ...
}: {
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
      port = 25569;
      dataDir = "/srv/minecraft/gtnh";
      ftp.dataDir = "/srv/minecraft/gtnh";

      resources = {
        memoryMax = "8G";
        cpuQuota = "400%";
      };
      backups = {
        enable = true;
        schedule = "02:00:00";
        stopServer = false;
        keepCount = 3;
        includes = ["World" "server.properties"];
        excludes = ["logs" "*.tmp"];
      };

      settings = {
        package = mdgh.packages.${pkgs.stdenv.hostPlatform.system}.gtnh-forge-1_7_10;
        jvmOpts = "-Xms6G -Xmx8G";
        environment.GTNH_FORGE_JAR = "forge-1.7.10-10.13.4.1614-1.7.10-universal.jar";
        serverProperties = {
          server-port = config.services.marisaGameHost.minecraftServers.gtnh.port;
          motd = "GregTech New Horizons";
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

  services.nginx.virtualHosts."panel.zenisoft.net.ua" = lib.nginx.mkProxy 8080 "";
}
