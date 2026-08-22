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
    "Gensokyo only welcomes those who are not afraid of GregTech"
    "Reimu blessed the first LV cable"
    "Marisa has already borrowed your voltmeter"
    "Patchouli studies the questbook like an ancient tome"
    "Sakuya stopped time to assemble a multiblock"
    "Cirno thinks RF is the strongest thing in the world"
    "Aya brought news of a new power line"
    "Yukari opened a gate straight to the next era"
    "Suwako blessed the water pump and the chunks"
    "Koishi found your base before you found copper"
    "Tenshi is checking whether the sky can handle an HV station"
    "At night even kappas assemble conveyors more quietly"
    "Fairies are arguing with automation again"
    "No one saw where the redstone buffer went"
    "This place is safe right up until the first incident"
    "In Gensokyo every recipe takes three pages"
    "The moon above the shrine shines better than any lamp"
    "The fog over the quest line looks suspiciously familiar"
    "If you hear laughter, a youkai and a cable are already nearby"
    "The shrine's heart is calm until Marisa finds the storage"
    "The library closes only for those who are noisy and in a hurry"
    "Flowers bloom even near the blast furnaces"
    "Annoying incidents are on the schedule along with the wipes"
    "Today's incident begins after the new machine starts up"
    "The wind over Gensokyo changes course and pipe direction"
    "Reimu's shrine is held together by prayers, stubbornness, and copper"
    "Legends here update faster than power schematics"
    "The dance of moonlight lasts until morning and until the next tier"
    "Arrows, charms, cables, and a little chaos"
    "Welcome to an era where youkai and engineers share one world"
    "Questbook first, incident second"
    "GTNH in Gensokyo: suffering, progress, and a whole lot of wiring"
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
    "${rotateBranding}/bin/rotate-gtnh-branding"
  ];
}
