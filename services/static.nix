{...}: {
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

  services.proftpd = {
    ftpUsers.koishi = {
      home = "/srv/files/koishi";
    };

    virtualHosts."ftp.zenisoft.net.ua" = {
      serverName = "Palace Archives";
      port = 2121;

      directories."/srv/files" = {
        limits."ALL" = {
          allowUser = ["koishi"];
          denyAll = true;
          extraConfig = ''
            Order Allow,Deny
            DenyAll
          '';
        };
      };
    };
  };
}
