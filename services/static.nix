{...}:
{
  services.nginx = {
    virtualHosts."static.zenisoft.net.ua" = {
      forceSSL = true;
      enableACME = true;

      root = "/srv/files";

      locations."/" = {
        extraConfig = ''
          autoindex on;
          autoindex_exact_size off;
          autoindex_localtime on;
        '';
      };
    };
  };

}
