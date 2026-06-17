{...}: {
  programs.lore = {
    enable = true;
    settings.pager = "less -FRX";
  };
  services.lore-server.enable = true;
}
