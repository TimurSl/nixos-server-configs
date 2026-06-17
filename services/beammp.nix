{
  config,
  pkgs,
  ...
}: let
  beammpServer = pkgs.callPackage ../packages/beammp-server.nix {};
  port = 30814;
  renderConfig = pkgs.writeShellScript "beammp-render-config" ''
    set -euo pipefail

    ${pkgs.coreutils}/bin/mkdir -p Resources
    auth_key="$(${pkgs.coreutils}/bin/cat ${config.age.secrets."beammp-authkey".path})"
    auth_key="''${auth_key//\\/\\\\}"
    auth_key="''${auth_key//\"/\\\"}"

    {
      printf '%s\n' '[General]'
      printf 'AuthKey = "%s"\n' "$auth_key"
      printf '%s\n' 'Name = "BeamMP Server"'
      printf '%s\n' 'Description = "BeamMP Default Description"'
      printf '%s\n' 'MaxPlayers = 6'
      printf '%s\n' 'Private = false'
      printf '%s\n' 'MaxCars = 1'
      printf '%s\n' 'Map = "/levels/gridmap_v2/info.json"'
      printf '%s\n' 'LogChat = true'
      printf '%s\n' 'ResourceFolder = "Resources"'
    } > ServerConfig.toml
  '';
in {
  age.secrets."beammp-authkey" = {
    file = ../secrets/beammp.authkey.age;
    owner = "marisa-game-host";
    mode = "0400";
  };
  age.secrets."beammp-void77-pass" = {
    file = ../secrets/beammp.void77.pass.age;
    owner = "root";
    mode = "0400";
  };

  services.marisaGameHost = {
    users.void77.hashedPasswordFile = config.age.secrets."beammp-void77-pass".path;

    servers.beammp = {
      enable = true;
      game = "beammp";
      autoStart = true;
      openFirewall = false;

      dataDir = "/srv/games/beammp";
      inherit port;

      accessUsers = ["void77"];
      allowedCommands = ["*"];
      blockedCommands = [];
      command = [
        "${beammpServer}/bin/BeamMP-Server"
        "--config=ServerConfig.toml"
      ];

      backups = {
        enable = true;
        stopServer = false;
        includes = ["Resources"];
        excludes = ["ServerConfig.toml"];
      };

      extraServiceConfig.ExecStartPre = [renderConfig];
    };
  };

  networking.firewall.allowedUDPPorts = [port];
}
