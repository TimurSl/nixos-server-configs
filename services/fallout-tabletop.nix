{...}: {
  services.fallout-tabletop-hub = {
    enable = true;
    port = 3017;
    nginx = {
      enable = true;
      domain = "fallout.zenisoft.net.ua";
    };
  };
}
