{
  config,
  lib,
  ...
}: let
  user = "larpfm";
in {
  services.postgresql = {
    ensureDatabases = [user];
    ensureUsers = [
      {
        name = user;
        ensureDBOwnership = true;
      }
    ];
  };

  services.larpfm = {
    enable = true;
    port = 5000;
    user = user;
    group = "larpfm";
    hostname = "fm.larpdhq.org";
    secretKeyFile = config.age.secrets."larpfm-secret".path;
    environmentFile = config.age.secrets."larpfm-env".path;
  };

  age.secrets."larpfm-secret" = {
    file = ../secrets/larpfm.secret.age;
    owner = "larpfm";
    mode = "0400";
  };

  age.secrets."larpfm-env" = {
    file = ../secrets/larpfm.env.age;
    owner = "larpfm";
    mode = "0400";
  };

  services.nginx.virtualHosts."fm.larpdev.pro" = lib.nginx.mkProxy 5000 "";

  services.patchouli = {
    # Patchouli instances define what to update. Webhook projects only map
    # token files to instances.
    instances.larpfm = {
      flakePath = "/var/nixos-config";
      flakeRef = null;
      user = "licking";
      inputs = ["larp-fm"];
      dates = "hourly";
      push = false;
      remote = "origin";
      branch = null;
      gitUserName = "patchouli";
      gitUserEmail = "patchouli@localhost";
      randomizedDelaySec = "0";
      persistent = true;
      notificationProviders = ["admin-telegram"];
      nixConfig = ''
        accept-flake-config = false
      '';
    };
  };
}
