{ pkgs, ... }:
{
  nixpkgs.overlays = [
    (final: prev: {
      pterodactyl-wings = prev.stdenv.mkDerivation {
        pname = "pterodactyl-wings";
        version = "1.0.0-beta24";

        src = prev.fetchurl {
          url = "https://github.com/pelican-dev/wings/releases/download/v1.0.0-beta24/wings_linux_amd64";
          sha256 = "sha256-5pxGofsSAtRlUG2RLeT7Uil7dRFj1okztJ+wJhMeRgw=";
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
    after = [ "network.target" "docker.service" ];
    wantedBy = [ "multi-user.target" ];
    restartIfChanged = false;
    serviceConfig = {
      ExecStart = "${pkgs.pterodactyl-wings}/bin/wings";
      Restart = "always";
      User = "root";
    };
  };

  services.nginx = {
    virtualHosts = {
      "node1.zenisoft.net.ua" = {
        forceSSL = true;
        enableACME = true;
        locations."/" = {
          proxyPass = "http://127.0.0.1:8089";
          proxyWebsockets = true;
          extraConfig = ''
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
            proxy_buffering off;
          '';
        };
      };
    };
  };

}
