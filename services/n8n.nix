{lib, ...}: {
  services.n8n.enable = true;
  services.n8n.openFirewall = false;
  services.n8n.environment.N8N_PORT = 9876;

  services.nginx.virtualHosts."n8n.zenisoft.net.ua" = lib.nginx.mkProxy 9876 "";
}
