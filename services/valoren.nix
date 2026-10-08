{lib, ...}: {
  services.nginx.virtualHosts."game.zenisoft.net.ua" = lib.nginx.mkProxy 14005 "";
}
