{config, ...}: {
  services.hartmanns-youkai-girl-bot = {
    enable = true;
    environmentFile = config.age.secrets."koishi-env".path;
    user = "hartmanns-youkai-girl-bot";
    group = "hartmanns-youkai-girl-bot";
    dataDir = "/var/lib/hartmanns-youkai-girl-bot";
    randomReplyChance = 0.01;
    markovOrder = 2;
    maxWords = 42;
  };

  age.secrets."koishi-env" = {
    file = ../secrets/koishi.env.age;
    owner = config.services.hartmanns-youkai-girl-bot.user;
    mode = "0400";
  };
}
