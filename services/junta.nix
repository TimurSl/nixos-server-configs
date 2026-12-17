{
  config,
  lib,
  ...
}: let
  # Токен бота от @BotFather: agenix -e secrets/junta.telegram-token.age
  # Пока файла нет, игра работает без Telegram.
  tokenSecret = ../secrets/junta.telegram-token.age;
  hasToken = builtins.pathExists tokenSecret;
in {
  # Хунта: браузерная стратегия с выборами и войнами.
  # Source: https://github.com/TimurSl/junta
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
