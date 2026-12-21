{
  config,
  lib,
  ...
}: let
  envSecret = ../secrets/domashki-bot.env.age;
  hasEnv = builtins.pathExists envSecret;
in {
  config = lib.mkIf hasEnv {
    services.domashki-bot = {
      enable = true;
      environmentFile = config.age.secrets."domashki-bot.env".path;
    };

    systemd.services.domashki-bot.restartTriggers = [envSecret];

    age.secrets."domashki-bot.env" = {
      file = envSecret;
      mode = "0400";
    };
  };
}
