{
  config,
  lib,
  lavis,
  lavis-extensions,
  pkgs,
  ...
}: let
  luser = "lavis";
  lgroup = "lavis";
in {
  services.lavis = {
    enable = true;
    user = luser;
    group = lgroup;
    home = "/var/lib/lavis";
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
        package = lavis.packages.x86_64-linux.lavis-extension-gaf;
        enable = true;
      }
      {
        id = "counter";
        package = lavis-extensions.packages.${pkgs.system}.counter;
        enable = true;
      }
    ];
  };

  users.users.${luser} = lib.systemUser.mkSystemUser luser {};
  users.groups.${lgroup} = {};

  age.secrets."lavis-env" = {
    file = ../secrets/lavis.env.age;
    owner = luser;
    group = lgroup;
    mode = "0400";
  };
}
