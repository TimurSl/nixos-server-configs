let
  recipients = [
    "age1d2mlattzw5nup2j0704hmpusuu2lqw5uwq8v2r0tlg2k6mh40alqekja7w"
    "age18khk3ykxlq9cxsp0kgpzgcv3r9uvjvzy50e280jlykl08nf2lgqqx3vkkm"
    "age1jhpl24ky3puppstf668edcu3kn9w32vczw0klevaz8lrrqjdnaxqx66eu2"
    "age1dt95ejq7w8flyeu9gkpfl75lkv37e84gdvrsfr20t6wa6fkreszs42hh9d"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJpB0lyFq9491BDcHPHm/CqwaeQw34IYiAlKRR2LMGzL"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIG4TIg8z9gUu8eTM23DUpH6zGc6Qmt3gk6XVFadn3mFF"
  ];
in {
  "secrets/coolpug.env.age".publicKeys = recipients;
  "secrets/larpfm.secret.age".publicKeys = recipients;
  "secrets/larpfm.env.age".publicKeys = recipients;
  "secrets/yarosh.netbird.setup.key.age".publicKeys = recipients;
  "secrets/obsidian.env.age".publicKeys = recipients;
  "secrets/docmost.secret.age".publicKeys = recipients;
  "secrets/docmost.db-pass.age".publicKeys = recipients;
  "secrets/docmost.smtp-pass.age".publicKeys = recipients;
  "secrets/excalidash.env.age".publicKeys = recipients;
  "secrets/lasttg.env.age".publicKeys = recipients;
  "secrets/becausebot.env.age".publicKeys = recipients;
  "secrets/poctikbot.token.age".publicKeys = recipients;
  "secrets/tguatobot.env.age".publicKeys = recipients;
  "secrets/tgautobot.c.age".publicKeys = recipients;
}
