{lib,...}:
{
  services.syncthing = {
    enable = true;

    user = "syncthing";
    group = "syncthing";

    dataDir = "/var/lib/syncthing";
    configDir = "/var/lib/syncthing/.config/syncthing";

    openDefaultPorts = true;
    guiAddress = "127.0.0.1:8384";
  };

  users.users.syncthing = {
    isSystemUser = true;
    group = "syncthing";
    home = "/var/lib/syncthing";
    createHome = true;
  };

  users.groups.syncthing = {};

  services.nginx.virtualHosts."sync.zenisoft.net.ua" =
    lib.nginx.mkProxy 8384 ''
      proxy_set_header Host 127.0.0.1:8384;
    '';
}
