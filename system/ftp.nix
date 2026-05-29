{config, ...}: {
  services.proftpd = {
    enable = true;
    globalConfig = {
      extraConfig = "TimeoutIdle 600";
      limits."WRITE" = {
        denyAll = true;
      };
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
