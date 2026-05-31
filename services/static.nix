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

  system.activationScripts.koishiFtpPassword = {
    deps = ["agenix" "groups" "users"];
    text = ''
      if [ ! -s ${config.age.secrets."koishi-pass".path} ]; then
        echo "Missing FTP password hash for koishi: ${config.age.secrets."koishi-pass".path}" >&2
        exit 1
      fi

      ${pkgs.coreutils}/bin/install -d -m 0750 -o proftpd -g proftpd /run/proftpd

      uid="$(${pkgs.coreutils}/bin/id -u koishi)"
      gid="$(${pkgs.coreutils}/bin/id -g koishi)"
      hash="$(${pkgs.coreutils}/bin/tr -d '\r\n' < ${config.age.secrets."koishi-pass".path})"

      printf 'koishi:%s:%s:%s::/srv/files:/run/current-system/sw/bin/nologin\n' "$hash" "$uid" "$gid" > /run/proftpd/koishi.passwd
      printf 'koishi:x:%s:koishi\n' "$gid" > /run/proftpd/koishi.group

      ${pkgs.coreutils}/bin/chown root:proftpd /run/proftpd/koishi.passwd /run/proftpd/koishi.group
      ${pkgs.coreutils}/bin/chmod 0640 /run/proftpd/koishi.passwd /run/proftpd/koishi.group

      ${pkgs.coreutils}/bin/mkdir -p /srv/files
      ${pkgs.coreutils}/bin/chown koishi:nginx /srv/files
      ${pkgs.coreutils}/bin/chmod 2755 /srv/files
    '';
  };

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
