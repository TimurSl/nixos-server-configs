{config, ...}: {
  security.acme.acceptTerms = true;
  security.acme.defaults.email = "contact@zenisoft.net.ua";
  security.acme.defaults.server = "https://acme-v02.api.letsencrypt.org/directory";
  security.acme.useSandbox = false;
}
