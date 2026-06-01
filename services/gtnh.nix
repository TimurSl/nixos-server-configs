{config, ...}: {
  age.secrets."yarosh-pass" = {
    file = ../secrets/mc.yarosh.pass.age;
    owner = "root";
    mode = "0400";
  };
  age.secrets."bear-pass" = {
    file = ../secrets/mc.bear.pass.age;
    owner = "root";
    mode = "0400";
  };
  services.marisaGameHost = {
    users.yarosh.hashedPasswordFile = config.age.secrets."yarosh-pass".path;
    users.bearbobo.hashedPasswordFile = config.age.secrets."bear-pass".path;

    minecraft.eula = true;
    minecraftServers.gtnh = {
      enable = true;
      accessUsers = ["yarosh" "bearbobo"];
      allowedCommands = ["*"];
      blockedCommands = [];
      settings = {
        package = inputs.mdgh.packages.${pkgs.stdenv.hostPlatform.system}.gtnh-forge-1_7_10;
        jvmOpts = "-Xms6G -Xmx8G";
        environment.GTNH_FORGE_JAR = "forge-1.7.10-10.13.4.1614-1.7.10-forgePatches.jar";
        serverProperties = {
          server-port = 25565;
          motd = "GregTech New Horizons";
        };
      };
    };
  };
}
