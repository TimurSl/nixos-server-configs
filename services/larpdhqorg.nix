{larpdhqdotorg, ...}: {
  services.nginx.virtualHosts."larpdev.pro" = {
    root = "${larpdhqdotorg}";
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      tryFiles = "$uri $uri/ =404";
    };
  };
}
