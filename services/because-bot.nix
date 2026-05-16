{config, ...}: let
  puser = "because-bot";
  pgroup = "because-bot";
in {
  services.because-bot = {
    enable = true;
    environmentFile = config.age.secrets."${puser}-env".path;
    user = puser;
    group = pgroup;
  };

  age.secrets."${puser}-env" = {
    file = ../secrets/becausebot.env.age;
    owner = puser;
    mode = "0400";
  };
}
