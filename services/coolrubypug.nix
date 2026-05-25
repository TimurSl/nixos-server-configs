{
  config,
  lib,
  ...
}: let
  user = "coolrubypug";
  group = "coolrubypug";
in {
  services.postgresql = {
    ensureDatabases = [user];
    ensureUsers = [
      {
        name = user;
        ensureDBOwnership = true;
        passwordFile = config.age.secrets."${user}-db-passwd".path;
      }
    ];
  };

  services.cool-ruby-pug = {
    enable = true;
    environmentFile = config.age.secrets."${user}-env".path;
    inherit user group;
  };

  age.secrets."${user}-env" = {
    file = ../secrets/coolrubypug.env.age;
    owner = user;
    mode = "0400";
  };

  age.secrets."${user}-webhook-token" = {
    file = ../secrets/coolrubypug.token.age;
    owner = user;
    mode = "0400";
  };

  age.secrets."${user}-db-passwd" = {
    file = ../secrets/coolrubypug.db.age;
    owner = user;
    mode = "0400";
  };

  services.flake-cd = {
    instances.coolrubypug = {
      flakePath = "/var/nixos-config";
      flakeRef = "/etc/nixos#pussy";
      user = "deploy";
      inputs = ["cool-ruby-pug"];
      dates = "hourly";
    };

    webhook = {
      projects.coolrubypug = {
        tokenFile = config.age.secrets."${user}-webhook-token".path;
        instance = "coolrubypug";
      };
    };
  };

  services.nginx.virtualHosts."pug.zenisoft.net.ua" = lib.nginx.mkProxy 4567 "";
}
