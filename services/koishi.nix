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
  };

  age.secrets."koishi-env" = {
    file = ../secrets/koishi.env.age;
    owner = config.services.hartmanns-youkai-girl-bot.user;
    mode = "0400";
  };
}
