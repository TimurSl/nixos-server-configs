{config, ...}: {
  services.erinerin = {
    enable = true;
    apiId = 37560413;
    apiHashFile = config.age.secrets."erinerin-hash".path;
    targetUserIds = [ 6907472017 8572543516 5384357632 ];
    premiumEmojiId = 5357101129069014739;
  };
  age.secrets."erinerin-hash" = {
    file = ../secrets/erinerin.hash.age;
    owner = "erinerin";
    mode = "0400";
  };
}
