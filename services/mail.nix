{config, ...}: {
  services.nginx = {
    virtualHosts.${config.mailserver.fqdn}.enableACME = true;
  };

  mailserver = {
    enable = true;
    stateVersion = 5;
    fqdn = "mail.larpdhq.org";
    domains = ["larpdhq.org"];

    x509.useACMEHost = config.mailserver.fqdn;

    accounts = {
      "nekohepott@larpdhq.org" = {
        hashedPasswordFile = config.age.secrets."neko-pass".path;
        aliases = ["nigger@larpdhq.org" "contact@larpdhq.org"];
      };
      "dinexxl@larpdhq.org" = {
        hashedPasswordFile = config.age.secrets."dinexxl-pass".path;
        aliases = ["fatty@larpdhq.org" "contact@larpdhq.org"];
      };
      "melvi@larpdhq.org" = {
        hashedPasswordFile = config.age.secrets."melvi-pass".path;
        aliases = ["contact@larpdhq.org"];
      };
      "b1u3rchie@larpdhq.org" = {
        hashedPasswordFile = config.age.secrets."b1u3rchie-pass".path;
        aliases = ["cutie@larpdhq.org" "contact@larpdhq.org"];
      };
    };
  };

  age.secrets."neko-pass" = {
    file = ../secrets/mail.neko.pass.age;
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
}
