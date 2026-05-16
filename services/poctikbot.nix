{config, ...}: let
  user = "poctikbot";
  group = "poctikbot";
in {
  services.poctikbot = {
    enable = true;
    tokenFile = config.age.secrets."poctik-secret".path;
    inherit user group;
  };

  age.secrets."poctik-secret" = {
    file = ../secrets/poctikbot.token.age;
    owner = user;
    mode = "0400";
  };
}
