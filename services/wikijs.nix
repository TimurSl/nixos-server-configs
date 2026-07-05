{...}: {
  services.wikijs = {
    enable = true;

    settings = {
      port = 3000;
      security.securityTrustProxy = true;
      db = {
        type = "postgres";
        user = "wikijs";
        db = "wikijs";
      };
    };

    database.createLocally = true;

    nginx = {
      enable = true;
      hostName = "wiki.larpdev.pro";
      enableACME = true;
      forceSSL = true;
    };
  };
}
