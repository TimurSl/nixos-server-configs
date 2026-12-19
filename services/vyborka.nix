{
  config,
  lib,
  ...
}: let
  # Токен бота от @BotFather: agenix -e secrets/vyborka.telegram-token.age
  # Пароль веб-панели:         agenix -e secrets/vyborka.panel-password.age
  # Пока обоих файлов нет, сервис выключен.
  tokenSecret = ../secrets/vyborka.telegram-token.age;
  passwordSecret = ../secrets/vyborka.panel-password.age;
  hasSecrets = builtins.pathExists tokenSecret && builtins.pathExists passwordSecret;
in {
  # Что выберешь?: бот с вопросами «или-или», вопросы в веб-панели.
  # Source: https://github.com/TimurSl/vyborka
  services.vyborka = lib.mkIf hasSecrets {
    enable = true;
    domain = "vybor.zenisoft.net.ua";
    port = 8096;
    telegramTokenFile = config.age.secrets."vyborka-telegram-token".path;
    panelPasswordFile = config.age.secrets."vyborka-panel-password".path;
    intervalHours = 6;
  };

  age.secrets = lib.mkIf hasSecrets {
    "vyborka-telegram-token" = {
      file = tokenSecret;
      mode = "0400";
    };
    "vyborka-panel-password" = {
      file = passwordSecret;
      mode = "0400";
    };
  };
}
