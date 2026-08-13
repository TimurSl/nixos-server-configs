{config, ...}: let
  guser = "tgautobot";
  ggroup = "tgautobot";
in {
  services.telegram-automation-bot = {
    enable = true;
    tokenFile = config.age.secrets."tgautobot-env".path;
    workDir = "/var/lib/telegram-automation-bot";
    downloadDir = "/var/lib/telegram-automation-bot/downloads";
    #databasePath = "/var/lib/telegram-automation-bot/bot.sqlite3";
    cacheChatId = "-5277301573";
    cookiesFile = config.age.secrets."tgautobot-c".path;
    user = guser;
    group = ggroup;
    maxUploadMB = 1900;
    botApiBase = "http://127.0.0.1:8086";
  };

  systemd.services.telegram-automation-bot = {
    after = ["telegram-bot-api.service"];
    wants = ["telegram-bot-api.service"];
  };

  age.secrets."tgautobot-env" = {
    file = ../secrets/tguatobot.env.age;
    owner = guser;
    mode = "0400";
  };

  age.secrets."tgautobot-c" = {
    file = ../secrets/tgautobot.c.age;
    owner = guser;
    mode = "0400";
  };
  age.secrets."tgautobot-cd-token" = {
    file = ../secrets/tgautobot.cd.age;
    owner = guser;
    mode = "0400";
  };

  services.patchouli.instances.tgautobot = {
    flakePath = "/var/nixos-config";
    flakeRef = "/var/nixos-config#pussy";
    user = "licking";
    inputs = ["telegram-automation-bot"];
    dates = "daily";
    notificationProviders = ["admin-telegram"];
  };

  services.patchouli.webhook.projects.tgautobot = {
    tokenFile = config.age.secrets."tgautobot-cd-token".path;
    instance = "tgautobot";
  };
}
