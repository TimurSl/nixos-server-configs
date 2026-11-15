{...}: {
  services.chrony.enable = true;
  services.fail2ban.enable = true;
  services.nginx.enable = true;
  services.openssh.enable = true;
  services.postgresql.enable = true;
  virtualisation.docker.enable = true;
  system.autoUpgrade.enable = true;
  services.patchouli.enable = true;
  services.couchdb.enable = true;
  services.redis.servers."".enable = true;
  services.marisaGameHost.enable = false;
}
