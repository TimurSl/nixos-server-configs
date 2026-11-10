{...}: {
  services.chrony.enable = true;
  services.fail2ban.enable = true;
  services.jellyfin.enable = true;
  services.nginx.enable = true;
  services.openssh.enable = true;
  services.postgresql.enable = true;
  services.prowlarr.enable = true;
  services.radarr.enable = true;
  services.sonarr.enable = true;
  virtualisation.docker.enable = true;
  system.autoUpgrade.enable = true;
  services.patchouli.enable = true;
  services.couchdb.enable = true;
  services.redis.servers."".enable = true;
  services.marisaGameHost.enable = false;
}
