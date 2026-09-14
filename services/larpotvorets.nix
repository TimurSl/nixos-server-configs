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
    database = {
      createLocally = true;
      name = "larpotvorets";
      user = "larpotvorets";
    };
  };
  systemd.services.larpotvorets.environment.PGHOST = "/run/postgresql";
}
