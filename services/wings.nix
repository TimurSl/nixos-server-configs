{pkgs, ...}: {
  nixpkgs.overlays = [
    (final: prev: {
      pterodactyl-wings = prev.stdenv.mkDerivation {
        pname = "pterodactyl-wings";
        version = "1.0.0-beta25";

        src = prev.fetchurl {
          url = "https://github.com/pelican-dev/wings/releases/download/v1.0.0-beta25/wings_linux_amd64";
          sha256 = "174kq5lv5f6q7r8i0hbqqimcwqv3ckgxhrqnw4wqsidl5hqgicag";
        };

        dontUnpack = true;

        installPhase = ''
          mkdir -p $out/bin
          cp $src $out/bin/wings
          chmod +x $out/bin/wings
        '';
      };
    })
  ];

  environment.systemPackages = with pkgs; [
    pterodactyl-wings
  ];

  systemd.services.wings = {
    description = "Pelican Wings";
    after = ["network.target" "docker.service"];
    wantedBy = ["multi-user.target"];
    restartIfChanged = false;
    serviceConfig = {
      ExecStart = "${pkgs.pterodactyl-wings}/bin/wings";
      Restart = "always";
      User = "root";
    };
  };

  services.nginx.commonHttpConfig = ''
     proxy_headers_hash_max_size 1024;
    proxy_headers_hash_bucket_size 128;
     map $http_upgrade $connection_upgrade {
         default upgrade;
         ""      close;
     }
  '';

  services.nginx.virtualHosts."node1.zenisoft.net.ua" = {
    forceSSL = true;
    enableACME = true;
    http2 = true;
    locations = {
      "/" = {
        proxyPass = "http://127.0.0.1:8089";
        extraConfig = ''
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;
          proxy_buffering off;
          client_max_body_size 0;
        '';
      };

      "~ ^/api/servers/[a-zA-Z0-9-]+/ws$" = {
        proxyPass = "http://127.0.0.1:8089";
        proxyWebsockets = true;
        extraConfig = ''
          proxy_set_header Host $host;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Proto $scheme;
          proxy_buffering off;

          proxy_read_timeout 86400;
          proxy_send_timeout 86400;
        '';
      };
    };
  };
}
