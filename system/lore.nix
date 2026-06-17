{...}: {
  programs.lore = {
    enable = true;
    pager = "less -FRX";
  };
  services.lore-server.enable = true;
}
