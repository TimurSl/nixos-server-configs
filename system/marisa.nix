{...}: {
  services.marisaGameHost.ftp = {
    enable = true;
    passivePorts = {
      min = 50000;
      max = 50100;
    };
    umask = "007";
  };
}
