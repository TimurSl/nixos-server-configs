{
  config,
  lib,
  ...
}: let
  tokenSecret = ../secrets/vyborka.telegram-token.age;
  passwordSecret = ../secrets/vyborka.panel-password.age;
  hasSecrets = builtins.pathExists tokenSecret && builtins.pathExists passwordSecret;
in {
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
