{ ... }:
{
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
  services.flake-cd.enable = true;
  services.flake-cd.flakePath = "/var/nixos-config";
  services.flake-cd.dates = "*:*:00";
  services.flake-cd.user = "licking";
  services.couchdb.enable = true;
  services.redis.enable = true;
}
