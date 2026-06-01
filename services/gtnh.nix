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
      settings = {
        package = mdgh.packages.${pkgs.stdenv.hostPlatform.system}.gtnh-forge-1_7_10;
        jvmOpts = "-Xms6G -Xmx8G";
        environment.GTNH_FORGE_JAR = "forge-1.7.10-10.13.4.1614-1.7.10-universal.jar";
        serverProperties = {
          server-port = 25569;
          motd = "GregTech New Horizons";
        };
      };
    };
  };

  systemd.services.minecraft-server-gtnh.serviceConfig.ExecStartPre = lib.mkAfter [
    "+${pkgs.bash}/bin/bash -c 'mkdir -p logs && chown -R --reference=. logs && chmod -R u+w logs'"
  ];
}
