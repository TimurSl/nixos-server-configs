{config,...}: {
  services.opendub = {
    enable = true;
    domain = "dub.zenisoft.net.ua";
    workshopDownloader = true;
    steamcmdUsername = "topsmiley21";
    workshopAppId = 5020310;
    workshopDir = "/var/lib/opendub/packs";
    steamcmdDir = "/var/lib/opendub/steamcmd";
    wireGuardAdminCidrs = ["10.77.0.0/24"];
  };

  services.patchouli-deployment = {
    enable = true;
    instances.opendub = {
      flakePath = "/var/nixos-config";
      flakeRef = "/var/nixos-config#pussy";
      user = "licking";
      inputs = ["opendub-online"];
      dates = "daily";
    };
    webhook.projects.opendub = {
      tokenFile = config.age.secrets."opendub-cd-token".path;
      instance = "opendub";
    };
  };

  age.secrets."opendub-cd-token" = {
    file = ../secrets/opendub.cd.token.age;
    owner = "opendub";
    mode = "0400";
  };
}
