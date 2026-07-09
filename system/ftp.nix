{
  config,
  pkgs,
  ...
}: {
  services.proftpd = {
    enable = true;
    port = 21;

    package = pkgs.proftpd.overrideAttrs (oldAttrs: {
      buildInputs = (oldAttrs.buildInputs or []) ++ [pkgs.openssl];
      configureFlags =
        (oldAttrs.configureFlags or [])
        ++ [
          "--with-modules=mod_tls"
          "--enable-shadow"
        ];
    });

    passivePorts = {
      min = 50000;
      max = 50100;
    };

    globalConfig = {
      extraConfig = ''
        TimeoutIdle 600
        PersistentPasswd off
      '';
      tls = {
        enable = true;
        certFile = config.age.secrets."ftp-crt".path;
        keyFile = config.age.secrets."ftp-key".path;
      };
    };
  };

  age.secrets."ftp-crt" = {
    file = ../secrets/ftp.cert.age;
    owner = "proftpd";
    mode = "0400";
  };

  age.secrets."ftp-key" = {
    file = ../secrets/ftp.key.age;
    owner = "proftpd";
    mode = "0400";
  };
}
