{
  config,
  lib,
  pkgs,
  ...
}: let
  user = "telegram-bot-api";
  port = 8086;
  # domain = "tg.zenisoft.net.ua";
in {
  age.secrets."tg-bot-api.env" = {
    file = ../secrets/tg-bot-api.env.age;
    owner = user;
    mode = "0400";
  };

  users.users.${user} = {
    isSystemUser = true;
    group = user;
    home = "/var/lib/telegram-bot-api";
    createHome = true;
  };
  users.groups.${user} = {};

  systemd.services.telegram-bot-api = {
    description = "Telegram Bot API Server";
    after = ["network.target"];
    wantedBy = ["multi-user.target"];

    serviceConfig = {
      Type = "simple";
      User = user;
      Group = user;
      WorkingDirectory = "/var/lib/telegram-bot-api";
      ExecStart = pkgs.writeShellScript "tg-bot-api-start" ''
        set -e
        # The env file should contain API_ID and API_HASH
        source ${config.age.secrets."tg-bot-api.env".path}
        exec ${pkgs.telegram-bot-api}/bin/telegram-bot-api \
          --api-id="$API_ID" \
          --api-hash="$API_HASH" \
          --http-ip-address=127.0.0.1 \
          --http-port=${toString port} \
          --dir=/var/lib/telegram-bot-api \
          --local
      '';
      Restart = "always";
      RestartSec = "10s";
    };
  };

  #  services.nginx.virtualHosts.${domain} = lib.nginx.mkProxy port "";
}
