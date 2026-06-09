{pkgs, ...}: let
  user = "pelican";
in {
  users.users.${user} = {
    isSystemUser = true;
    group = user;
    home = "/var/lib/${user}";
    createHome = true;
  };
  users.groups.${user} = {};

  environment.systemPackages = with pkgs; [
    php82
    php82Packages.composer
  ];

  systemd.tmpfiles.rules = [
    "d /run/php 0755 nginx nginx -"
  ];

  services.phpfpm.pools.${user} = {
    inherit user;
    group = user;
    phpPackage = pkgs.php82.withExtensions ({all, ...}:
      with all; [
        bcmath
        ctype
        curl
        dom
        fileinfo
        gd
        gettext
        filter
        intl
        mbstring
        openssl
        pdo
        pdo_mysql
        session
        tokenizer
        xml
        zip
        zlib
        pgsql
        pdo_pgsql
        pdo_sqlite
        sqlite3
      ]);

    settings = {
      "listen" = "/run/php/php-fpm.sock";
      "listen.owner" = "nginx";
      "listen.group" = "nginx";
      "pm" = "dynamic";
      "pm.max_children" = 64;
      "pm.start_servers" = 10;
      "pm.min_spare_servers" = 5;
      "pm.max_spare_servers" = 15;
    };
  };

  services.postgresql = {
    ensureDatabases = ["pelican"];
    ensureUsers = [
      {
        name = "pelican";
        ensureDBOwnership = true;
      }
    ];
  };

  services.nginx = {
    virtualHosts = {
      "srv1.zenisoft.net.ua" = {
        #forceSSL = true;
        #enableACME = true;
        root = "/var/www/pelican/public";

        extraConfig = ''
          index index.php;
          client_max_body_size 100m;
          client_body_timeout 120s;
          sendfile off;

          add_header X-Content-Type-Options nosniff;
          add_header X-XSS-Protection "1; mode=block";
          add_header X-Robots-Tag none;
          add_header Content-Security-Policy "frame-ancestors 'self'";
          add_header X-Frame-Options DENY;
          add_header Referrer-Policy same-origin;
        '';

        locations."/" = {
          tryFiles = "$uri $uri/ /index.php?$query_string";
        };

        locations."~ \\.php$" = {
          extraConfig = ''
            fastcgi_split_path_info ^(.+\.php)(/.+)$;
            fastcgi_pass unix:/run/php/php-fpm.sock;
            fastcgi_index index.php;
            include ${pkgs.nginx}/conf/fastcgi_params;
            fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
            fastcgi_param PHP_VALUE "upload_max_filesize = 100M \n post_max_size=100M";
            fastcgi_param HTTP_PROXY "";
            fastcgi_intercept_errors off;
            fastcgi_buffer_size 16k;
            fastcgi_buffers 4 16k;
            fastcgi_connect_timeout 300;
            fastcgi_send_timeout 300;
            fastcgi_read_timeout 300;
          '';
        };

        locations."~ /\\.ht" = {
          extraConfig = "deny all;";
        };
      };
    };
  };
}
