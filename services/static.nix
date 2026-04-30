{...}
{
  services.nginx = {
    virtualHosts."files.example.com" = {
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
