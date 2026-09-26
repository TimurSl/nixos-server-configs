{
  config,
  pkgs,
  ...
}: {
  services.dota-voice-bot = {
    enable = true;
    dataDir = "/var/lib/dota-voice-bot/data";
    tokenFile = config.age.secrets."dotasoundpad-env".path;
    logLevel = "info";
    audioHttp = {
      enable = true;
      bindAddress = "127.0.0.1";
      port = 8765;
      publicBaseUrl = "https://soundpad.zenisoft.net.ua";
    };
  };

  age.secrets."dotasoundpad-env" = {
    file = ../secrets/dotasoundpad.env.age;
    owner = "dota-voice-bot";
    mode = "0400";
  };

  services.nginx.virtualHosts."soundpad.zenisoft.net.ua" = {
    enableACME = true;
    forceSSL = true;

    locations."/" = {
      proxyPass = "http://127.0.0.1:8765";
    };
  };
}
