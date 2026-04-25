{ config, pkgs, ... }:

let
  ts6 = pkgs.stdenv.mkDerivation {
    name = "teamspeak6-server";
    src = pkgs.fetchurl {
      url = "https://github.com/teamspeak/teamspeak6-server/releases/download/v6.0.0-beta9/teamspeak6-server-linux-amd64.tar.xz";
      sha256 = "bc2e86eca848e9c059892129ee8786d015738d1115c4dd8f697b0604d50b3772";
    };

    sourceRoot = ".";

    installPhase = ''
      mkdir -p $out/opt/ts6
      cp -r ./* $out/opt/ts6/
    '';
  };
in
{
  users.users.ts6 = {
    isSystemUser = true;
    group = "ts6";
    home = "/var/lib/ts6";
    createHome = true;
  };

  users.groups.ts6 = {};

  systemd.services.ts6 = {
    description = "TeamSpeak 6 Server";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];

    serviceConfig = {
      User = "ts6";
      Group = "ts6";
      WorkingDirectory = "/var/lib/ts6";
      ExecStartPre = ''
            ${pkgs.coreutils}/bin/ln -sfn ${ts6}/opt/ts6/sql /var/lib/ts6/sql
          '';
      ExecStart = "${ts6}/opt/ts6/tsserver";
      Restart = "always";
      Environment = [
            "TSSERVER_LICENSE_ACCEPTED=accept"
          ];
      
    };
  };

  networking.firewall.allowedUDPPorts = [ 9987 ];
  networking.firewall.allowedTCPPorts = [ 30033 10011 ];
}
