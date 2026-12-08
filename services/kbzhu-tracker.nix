{
  config,
  pkgs,
  lib,
  kbzhu-tracker,
  ...
}: let
  domain = "kbzhu.zenisoft.net.ua";
  port = 8431;
  package = pkgs.callPackage ../packages/kbzhu-tracker.nix {src = kbzhu-tracker;};
in {
  age.secrets."kbzhu-tracker.env" = {
    file = ../secrets/kbzhu-tracker.env.age;
    mode = "0400";
  };

  systemd.services.kbzhu-tracker = {
    description = "KBZHU tracker (FastAPI + SQLite + Gemini)";
    after = ["network.target"];
    wantedBy = ["multi-user.target"];
    restartTriggers = ["${config.age.secrets."kbzhu-tracker.env".file}"];

    environment = {
      KBZHU_DB_PATH = "/var/lib/kbzhu-tracker/nutrition.db";
      GEMINI_MODEL = "gemini-3.5-flash-lite";
      DOMAIN = domain;
      HTTPS_ONLY = "true";
    };

    serviceConfig = {
      ExecStart = "${package}/bin/kbzhu-tracker --host 127.0.0.1 --port ${toString port} --proxy-headers";
      EnvironmentFile = config.age.secrets."kbzhu-tracker.env".path;

      DynamicUser = true;
      StateDirectory = "kbzhu-tracker";
      WorkingDirectory = "/var/lib/kbzhu-tracker";

      Restart = "on-failure";
      RestartSec = "5s";

      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;
    };
  };

  services.nginx.virtualHosts.${domain} = lib.nginx.mkProxy port ''
    client_max_body_size 20m;
  '';
}
