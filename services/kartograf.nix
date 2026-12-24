{
  pkgs,
  lib,
  inputs,
  ...
}: let
  domain = "game1.zenisoft.net.ua";
  port = 8432;
  package = pkgs.callPackage ../packages/kartograf.nix {src = inputs.kartograf;};
in {
  systemd.services.kartograf = {
    description = "Kartograf browser game (github:TimurSl/claude-vibecoded-game-2)";
    after = ["network.target"];
    wantedBy = ["multi-user.target"];

    environment.PORT = toString port;

    serviceConfig = {
      ExecStart = "${package}/bin/kartograf";

      DynamicUser = true;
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

  services.nginx.virtualHosts.${domain} = lib.nginx.mkProxy port "";
}
