{ config, cool-pug-bot, pkgs, ... }:
{
  services.postgresql = {
    ensureDatabases = [ "coolpug" ];
    ensureUsers = [
      {
        name = "coolpug";
        ensureDBOwnership = true;
      }
    ];
  };

  services.cool-pug-bot = {
    enable = true;
    user  = "coolpug";
    group = "coolpug";
    package = cool-pug-bot.packages.${pkgs.system}.default;

    environmentFile = config.age.secrets."coolpugenv".path;
  };
  age.secrets."coolpugenv" = {
    file = ../secrets/coolpug.env.age;
    owner = "coolpug";
    mode  = "0400";
  };
}
