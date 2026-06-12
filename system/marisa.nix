{lib, ...}: {
  services.marisaGameHost.ftp = {
    enable = true;
    passivePorts = {
      min = 50000;
      max = 50100;
    };
    umask = "007";
  };
  services.nginx.virtualHosts."panel.zenisoft.net.ua" = lib.nginx.mkProxy 8080 "";
}
