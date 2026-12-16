# nix-autodeploy: веб-морда, куда вставляешь docker-compose / Dockerfile / fly.toml / Procfile,
# и root-применялка, которая кладёт сервис в services/autogen/<имя>.nix, проверяет конфиг
# через nix eval и сборку, делает nixos-rebuild switch и коммитит в /var/nixos-config.
#
# Морда: https://cd.zenisoft.net.ua/ (там же, где вебхук Patchouli на /patchouli).
# Токен генерируется на сервере при первом запуске, в git его нет:
#   sudo cat /var/lib/nix-autodeploy/token
# С этим токеном можно деплоить что угодно от root, береги его как пароль root.
{lib, ...}: {
  services.nix-autodeploy = {
    enable = true;
    configDir = "/var/nixos-config";
    host = "pussy";
    listen = "127.0.0.1:8090";
  };

  services.nginx.virtualHosts."cd.zenisoft.net.ua".locations."/" =
    lib.nginx.mkLocationProxy 8090 ''
      client_max_body_size 2m;
    '';
}
