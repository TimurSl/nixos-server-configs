{larpdhqdotorg, ...}: {
  services.nginx.virtualHosts."larpdhq.org" = {
    root = "${larpdhqdotorg}";
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      tryFiles = "$uri $uri/ =404";
    };
  };
}
