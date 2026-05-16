{
  config,
  cool-pug-bot,
  pkgs,
  ...
}: let
  user = "coolpug";
  group = "coolpug";
in {
  services.postgresql = {
    ensureDatabases = [user];
    ensureUsers = [
      {
        name = user;
        ensureDBOwnership = true;
      }
    ];
  };

  services.cool-pug-bot = {
    enable = true;
    inherit user group;
    package = cool-pug-bot.packages.${pkgs.stdenv.hostPlatform.system}.default;
    environmentFile = config.age.secrets."${user}-env".path;
  };

  age.secrets."${user}-env" = {
    file = ../secrets/coolpug.env.age;
    owner = user;
    mode = "0400";
  };
}
