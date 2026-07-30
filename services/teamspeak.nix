{
  config,
  pkgs,
  ...
}: let
  version = "v6.0.0-beta12.1";
  ts6 = pkgs.stdenv.mkDerivation {
    name = "teamspeak6-server";
    src = pkgs.fetchurl {
      url = "https://github.com/teamspeak/teamspeak6-server/releases/download/${version}/teamspeak6-server-linux-amd64.tar.xz";
      sha256 = "161gzfqynj98kkms6983sv9dhw89fv9brvf9fkzh1qvmsnvikby1";
    };

    sourceRoot = ".";

    installPhase = ''
      mkdir -p $out/opt/ts6
      cp -r ./* $out/opt/ts6/
    '';
  };
in {
  users.users.ts6 = {
    isSystemUser = true;
    group = "ts6";
    home = "/var/lib/ts6";
    createHome = true;
  };

  users.groups.ts6 = {};

  systemd.services.ts6 = {
    description = "TeamSpeak 6 Server";
    wantedBy = ["multi-user.target"];
    after = ["network.target"];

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
        "TSSERVER_SFU_ENABLED=1"
        "TSSERVER_SFU_PORT=9988"
        "TSSERVER_SFU_PUBLIC_IP=185.229.119.209"
      ];
    };
  };

  networking.firewall.allowedUDPPorts = [9987 9988];
  networking.firewall.allowedTCPPorts = [30033 10011 10080 10443];
}
