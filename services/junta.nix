{
  config,
  lib,
  ...
}: let
  tokenSecret = ../secrets/junta.telegram-token.age;
  hasToken = builtins.pathExists tokenSecret;
in {
  services.junta = {
    enable = true;
    domain = "junta.zenisoft.net.ua";
    port = 8095;
    telegram = lib.mkIf hasToken {
      tokenFile = config.age.secrets."junta-telegram-token".path;
      chatId = "@politicsmapgame";
    };
  };

  age.secrets = lib.mkIf hasToken {
    "junta-telegram-token" = {
      file = tokenSecret;
      mode = "0400";
    };
  };
}
