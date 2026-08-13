{config, ...}: {
  services.patchouli = {
    enable = true;

    notificationProviders.admin-telegram = {
      type = "telegram";
      telegram = {
        botTokenFile = config.age.secrets."latenrs-telegram-token".path;
        chatId = "999034568";
        disableNotification = false;
      };
    };

    webhook = {
      enable = true;
      host = "127.0.0.1";
      port = 8788;
      path = "/patchouli";
      verboseLogging = true;
    };
  };

  services.nginx.virtualHosts."cd.zenisoft.net.ua" = {
    forceSSL = true;
    enableACME = true;

    locations."/patchouli" = {
      proxyPass = "http://127.0.0.1:8788/patchouli";

      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
      '';
    };
  };
  age.secrets."larpfm-secret" = {
    file = ../secrets/larpfm.secret.age;
    owner = "larpfm";
    mode = "0400";
  };
}
