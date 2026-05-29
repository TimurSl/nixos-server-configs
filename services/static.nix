{config,...}: {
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
    "d /srv/files 0755 koishi nginx -"
  ];

  services.proftpd = {
    ftpUsers.koishi = {
      home = "/srv/files/";
      hashedPasswordFile = config.age.secrets."koishi-pass".path;
    };

    globalConfig.directories."/srv/files" = {
      limits."ALL" = {
        allowUser = ["koishi"];
        extraConfig = ''
          Order Allow,Deny
          DenyAll
        '';
      };
    };
  };

  age.secrets."koishi-pass" = {
    file = ../secrets/ftp.koishi.pass.age;
    owner = "proftpd";
    mode = "0400";
  };

}
