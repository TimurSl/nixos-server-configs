{config, ...}: {
  services.fraud-youkai-girl-bot = {
    enable = true;
    environmentFile = config.age.secrets."satori-env".path;
    user = "fraud-youkai-girl-bot";
    group = "fraud-youkai-girl-bot";
    dataDir = "/var/lib/fraud-youkai-girl-bot";
    randomReplyChance = 0.01;
    markovOrder = 3;
    maxWords = 16;
  };

  age.secrets."satori-env" = {
    file = ../secrets/satori.env.age;
    owner = config.services.fraud-youkai-girl-bot.user;
    mode = "0400";
  };
}
