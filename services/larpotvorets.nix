{config, ...}: {
  services.larpotvorets = {
    enable = true;
    domain = "shame.larpdev.pro";
    port = 2313;
    dataDir = "/var/lib/larpotvorets";
    nginx = {
      enable = true;
      enableACME = true;
    };
  };
}
