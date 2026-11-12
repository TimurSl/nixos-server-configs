{config, ...}: {
  services.unigif = {
    enable = true;
    publicUrl = "https://gifs.zenisoft.net.ua";
    initialOwner = {
      username = "owner";
      passwordFile = config.age.secrets."unigif-owner-password".path;
    };
    nginx.enable = true;
  };

  age.secrets."unigif-owner-password" = {
    file = ../secrets/unigif.password.age;
    owner = "unigif";
    mode = "0400";
  };
}
