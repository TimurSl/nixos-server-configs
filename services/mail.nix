{
  config,
  pkgs,
  ...
}: {
  services.nginx = {
    virtualHosts.${config.mailserver.fqdn}.enableACME = true;
  };

  mailserver = {
    enable = true;
    stateVersion = 5;
    fqdn = "mail.larpdev.pro";
    domains = ["larpdev.pro"];
    dkim = {
      enable = true;
      domains."larpdev.pro".selectors = {
        "${config.mailserver.dkim.defaults.selector}" = {};
      };
    };
    srs = {
      enable = true;
      domain = "srs.larpdev.pro";
    };

    fullTextSearch = {
      enable = true;
      autoIndex = true;
      fallback = false;
    };

    x509.useACMEHost = config.mailserver.fqdn;

    accounts = {
      "nekohepott@larpdev.pro" = {
        hashedPasswordFile = config.age.secrets."neko-pass".path;
        aliases = ["nigger@larpdev.pro" "contact@larpdev.pro"];
      };
      "dinexxl@larpdev.pro" = {
        hashedPasswordFile = config.age.secrets."dinexxl-pass".path;
        aliases = ["nigger@larpdev.pro" "fatty@larpdev.pro" "contact@larpdev.pro"];
      };
      "melvi@larpdev.pro" = {
        hashedPasswordFile = config.age.secrets."melvi-pass".path;
        aliases = ["nigger@larpdev.pro" "contact@larpdev.pro"];
      };
      "b1u3rchie@larpdev.pro" = {
        hashedPasswordFile = config.age.secrets."b1u3rchie-pass".path;
        aliases = ["cutie@larpdev.pro" "contact@larpdev.pro"];
      };
      "magicbearbo@larpdev.pro" = {
        hashedPasswordFile = config.age.secrets."bear-pass".path;
        aliases = ["bear@larpdev.pro" "contact@larpdev.pro"];
      };
      "m1lkydev@larpdev.pro" = {
        hashedPasswordFile = config.age.secrets."momer-pass".path;
        aliases = ["themomer@larpdev.pro" "contact@larpdev.pro"];
      };
      "no-reply@larpdev.pro" = {
        hashedPasswordFile = config.age.secrets."noreply-pass".path;
      };
    };
  };

  age.secrets."neko-pass" = {
    file = ../secrets/mail.neko.pass.age;
    owner = "dovecot2";
    mode = "0400";
  };
  age.secrets."noreply-pass" = {
    file = ../secrets/mail.noreply.pass.age;
    owner = "dovecot2";
    mode = "0400";
  };
  age.secrets."momer-pass" = {
    file = ../secrets/mail.momer.pass.age;
    owner = "dovecot2";
    mode = "0400";
  };
  age.secrets."bear-pass" = {
    file = ../secrets/mail.bear.pass.age;
    owner = "dovecot2";
    mode = "0400";
  };
  age.secrets."melvi-pass" = {
    file = ../secrets/mail.melvi.pass.age;
    owner = "dovecot2";
    mode = "0400";
  };
  age.secrets."dinexxl-pass" = {
    file = ../secrets/mail.dinx.pass.age;
    owner = "dovecot2";
    mode = "0400";
  };
  age.secrets."b1u3rchie-pass" = {
    file = ../secrets/mail.b1u3.pass.age;
    owner = "dovecot2";
    mode = "0400";
  };

  services.roundcube = {
    enable = true;
    hostName = "webmail.larpdev.pro";
    package = pkgs.roundcube.withPlugins (
      plugins:
        with plugins; [
          persistent_login
        ]
    );

    plugins = [
      "persistent_login"
      "managesieve"
    ];
    dicts = with pkgs.aspellDicts; [
      en
    ];
    maxAttachmentSize = config.mailserver.messageSizeLimit / 1024 / 1024;
    extraConfig = ''
      $config['imap_host'] = "ssl://${config.mailserver.fqdn}";
      $config['smtp_host'] = "ssl://${config.mailserver.fqdn}";
      $config['smtp_user'] = "%u";
      $config['smtp_pass'] = "%p";

      $config['managesieve_host'] = "tls://${config.mailserver.fqdn}";
      $config['managesieve_port'] = 4190;
      $config['managesieve_usetls'] = true;
    '';
  };

  services.nginx.virtualHosts.${config.services.roundcube.hostName} = {
    enableACME = true;
    forceSSL = true;
  };
}
