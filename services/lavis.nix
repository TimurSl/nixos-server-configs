{
  config,
  inputs,
  ...
}: let
  luser = "lavis";
  lgroup = "lavis";
in {
  services.lavis = {
    enable = true;
    user = luser;
    group = lgroup;
    credentialsEnvironmentFile = config.age.secrets."lavis-env".path;
    fastfetchProfile = {
      version = 1;
      logo = "NixOS";
      structure = ["title" "os" "kernel"];
    };
    settings.prefix = "!";
    extensions = [
      {
        id = "gaf";
        package = inputs.lavis.packages.x86_64-linux.lavis-extension-gaf;
        enable = true;
      }
    ];
  };
  age.secrets."lavis-env" = {
    file = ../secrets/lavis.env.age;
    owner = luser;
    group = lgroup;
    mode = "0400";
  };
}
