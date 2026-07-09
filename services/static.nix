{
  config,
  lib,
  pkgs,
  ...
}: {
  services.nginx = {
    virtualHosts."files.zenisoft.net.ua" = {
      forceSSL = true;
      enableACME = true;

      root = "/srv/files";

      locations."/" = {
        root = "/srv/files";
        index = "___no_index___";

        extraConfig = ''
          autoindex on;
          autoindex_exact_size off;
          autoindex_localtime on;
        '';
      };
    };
  };

  systemd.tmpfiles.rules = [
    "d /srv/files 2755 koishi nginx -"
    "Z /srv/files 2755 koishi nginx -"
    "d /run/proftpd 0750 proftpd proftpd -"
  ];

  users.users.koishi = {
    isSystemUser = true;
    isNormalUser = lib.mkForce false;
    group = lib.mkForce "koishi";
    extraGroups = ["nginx"];
  };
  users.groups.koishi = {};

  users.users.proftpd.extraGroups = ["shadow"];
  

  services.proftpd = {
    ftpUsers.koishi = {
      home = "/srv/files/";
      hashedPasswordFile = config.age.secrets."koishi-pass".path;
    };

    globalConfig.directories."/srv/files" = {
      extraConfig = "Umask 022 022";
      limits."ALL" = {
        allowUser = ["koishi"];
        denyAll = true;
      };
    };
  };

  age.secrets."koishi-pass" = {
    file = ../secrets/ftp.koishi.pass.age;
    owner = "proftpd";
    mode = "0400";
  };
}
