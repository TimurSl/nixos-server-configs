{lib, ...}: {
  services.nginx.virtualHosts."dune.zenisoft.net.ua" = lib.nginx.mkProxy 9693 "";
}
