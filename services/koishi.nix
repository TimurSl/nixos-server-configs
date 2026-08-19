{config, ...}: {
  services.hartmanns-youkai-girl-bot = {
    enable = true;
    enableUserbot = true;
    environmentFile = config.age.secrets."koishi-env".path;
    user = "hartmanns-youkai-girl-bot";
    group = "hartmanns-youkai-girl-bot";
    dataDir = "/var/lib/hartmanns-youkai-girl-bot";
    randomReplyChance = 0.05;
    markovOrder = 2;
    maxWords = 56;
    botApiBase = "http://127.0.0.1:8086";
  };

  age.secrets."koishi-env" = {
    file = ../secrets/koishi.env.age;
    owner = config.services.hartmanns-youkai-girl-bot.user;
    mode = "0400";
  };

  age.secrets."koishi-cd-token" = {
    file = ../secrets/koishi.cd.key.age;
    mode = "0400";
  };

  services.patchouli = {
    instances.koishi = {
      flakePath = "/var/nixos-config";
      flakeRef = "/var/nixos-config#pussy";
      user = "licking";
      inputs = ["hartmanns-youkai-girl-bot"];
      dates = "daily";
      notificationProviders = ["admin-telegram"];
    };

    webhook.projects.koishi = {
      tokenFile = config.age.secrets."koishi-cd-token".path;
      instance = "koishi";
    };
  };
}
