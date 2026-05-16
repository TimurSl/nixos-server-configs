{
  config,
  pkgs,
  ...
}: {
  services.nginx = {
    virtualHosts."nix.zenisoft.net.ua" = {
      enableACME = true;
      forceSSL = true;

      root = "/var/www/why-nix-matters/";

      locations."/" = {
        extraConfig = ''
          autoindex on;
        '';
      };
    };
  };
}
