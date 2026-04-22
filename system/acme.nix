{ config, ... }:
{
  security.acme.acceptTerms = true;
  security.acme.defaults.email = "lardphq-acme@localhost";
}
