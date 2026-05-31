{config, ...}: {
  age.secrets."fireshare-env" = {
    file = ../secrets/fireshare.env.age;
    owner = "fireshare";
    mode = "0400";
  };

  services.fireshare = {
    enable = true;
    domain = "clips.zenisoft.net.ua";
    environmentFiles = [config.age.secrets."fireshare-env".path];
    port = 9203;
  };

  services.nginx.virtualHosts.${config.services.fireshare.domain} = {
    enableACME = true;
    forceSSL = true;
  };
}
