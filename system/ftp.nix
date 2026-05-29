{
  config,
  pkgs,
  ...
}: {
  services.proftpd = {
    port = 21;
    enable = true;
    package = pkgs.proftpd.overrideAttrs (oldAttrs: {
      buildInputs = (oldAttrs.buildInputs or []) ++ [pkgs.openssl];
      configureFlags = (oldAttrs.configureFlags or []) ++ ["--with-modules=mod_tls"];
    });
    globalConfig = {
      extraConfig = ''
        TimeoutIdle 600
        AuthOrder mod_auth_file.c
        AuthUserFile /run/proftpd/koishi.passwd
        AuthGroupFile /run/proftpd/koishi.group
        PersistentPasswd off
        PassivePorts 40000 40100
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

  networking.firewall.allowedTCPPorts = [21];
  networking.firewall.allowedTCPPortRanges = [
    {
      from = 40000;
      to = 40100;
    }
  ];
}
