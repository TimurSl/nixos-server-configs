let
  hosts = {
    pussyserver = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJpB0lyFq9491BDcHPHm/CqwaeQw34IYiAlKRR2LMGzL";
    spice-must-flow = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFWBx6qGHUP8wCsT03IxURtQkEwgI6gZPas0lXavYT0H";
  };

  users = {
    melvi = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEETuYo8vW18NQN1ha1fB/zxd8ZoM9Cfe+rk5unXNv74";
  };

  groups = {
    hosts = builtins.attrValues hosts;
    users = builtins.attrValues users;
    all = builtins.attrValues hosts ++ builtins.attrValues users;
  };
in {
  "secrets/coolpug.env.age".publicKeys = groups.all;
  "secrets/larpfm.secret.age".publicKeys = groups.all;
  "secrets/larpfm.env.age".publicKeys = groups.all;
  "secrets/yarosh.netbird.setup.key.age".publicKeys = groups.all;
  "secrets/obsidian.env.age".publicKeys = groups.all;
  "secrets/obsidian-livesync.pass.age".publicKeys = groups.all;
  "secrets/docmost.secret.age".publicKeys = groups.all;
  "secrets/docmost.db-pass.age".publicKeys = groups.all;
  "secrets/docmost.smtp-pass.age".publicKeys = groups.all;
  "secrets/excalidash.env.age".publicKeys = groups.all;
  "secrets/lasttg.env.age".publicKeys = groups.all;
  "secrets/becausebot.env.age".publicKeys = groups.all;
  "secrets/poctikbot.token.age".publicKeys = groups.all;
  "secrets/tguatobot.env.age".publicKeys = groups.all;
  "secrets/tgautobot.c.age".publicKeys = groups.all;
  "secrets/tgautobot.cd.age".publicKeys = groups.all;
  "secrets/coolrubypug.env.age".publicKeys = groups.all;
  "secrets/coolrubypug.token.age".publicKeys = groups.all;
  "secrets/tg-bot-api.env.age".publicKeys = groups.all;
  "secrets/ftp.key.age".publicKeys = groups.all;
  "secrets/ftp.cert.age".publicKeys = groups.all;
  "secrets/ftp.koishi.pass.age".publicKeys = groups.all;
  "secrets/mail.melvi.pass.age".publicKeys = groups.all;
  "secrets/mail.bear.pass.age".publicKeys = groups.all;
  "secrets/mail.momer.pass.age".publicKeys = groups.all;
  "secrets/mail.noreply.pass.age".publicKeys = groups.all;
  "secrets/fireshare.env.age".publicKeys = groups.all;
  "secrets/mc.yarosh.pass.age".publicKeys = groups.all;
  "secrets/mc.bear.pass.age".publicKeys = groups.all;
  "secrets/beammp.authkey.age".publicKeys = groups.all;
  "secrets/beammp.void77.pass.age".publicKeys = groups.all;
  "secrets/ttv-auth.age".publicKeys = groups.all;
  "secrets/dsh-auth.age".publicKeys = groups.all;
  "secrets/wireguard-server-key.age".publicKeys = groups.hosts;
  "secrets/lore.secret.age".publicKeys = groups.all;
  "secrets/authentik.env.age".publicKeys = groups.all;
  "secrets/lore-auth-private.pem.age".publicKeys = groups.all;
  "secrets/lore-auth-jwks.json.age".publicKeys = groups.all;
  "secrets/erinerin.hash.age".publicKeys = groups.all;
  "secrets/hermes.env.age".publicKeys = groups.all;
  "secrets/lavis.env.age".publicKeys = groups.all;
  "secrets/newsbot.env.age".publicKeys = groups.all;
  "secrets/patchouli-newsbot.token.age".publicKeys = groups.all;
  "secrets/latenrs-telegram-token.age".publicKeys = groups.all;
  "secrets/koishi.env.age".publicKeys = groups.all;
  "secrets/satori.env.age".publicKeys = groups.all;
  "secrets/koishi.cd.key.age".publicKeys = groups.all;
  "secrets/dotasoundpad.env.age".publicKeys = groups.all;
  "secrets/opendub.cd.token.age".publicKeys = groups.all;
  "secrets/paperclip.env.age".publicKeys = groups.all;
  "secrets/unigif.password.age".publicKeys = groups.all;
  "secrets/xmpp.turn-secret.age".publicKeys = groups.all;
  "secrets/anki.pass.age".publicKeys = groups.all;
  "secrets/kbzhu-tracker.env.age".publicKeys = groups.all;
  "secrets/papich-tts.token.age".publicKeys = groups.all;
  "secrets/papich-tts.env.age".publicKeys = groups.all;
  "secrets/junta.telegram-token.age".publicKeys = groups.all;
  "secrets/vyborka.telegram-token.age".publicKeys = groups.all;
  "secrets/vyborka.panel-password.age".publicKeys = groups.all;
  "secrets/domashki-bot.env.age".publicKeys = groups.all;
  "secrets/calagopus.env.age".publicKeys = groups.all;
}
