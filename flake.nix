{
  description = "NixOS configuration";

  inputs = {
    self.submodules = true;
    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    larp-fm.url = "git+https://codeberg.org/larpdHQ/larp.fm";
    cool-pug-bot.url = "git+https://codeberg.org/melvi/cool-pug-telegram-bot-remastered";
    lasttg.url = "git+https://codeberg.org/larpdHQ/lastTG";
    because-bot.url = "git+https://codeberg.org/melvi/because-bot";
    poctik-bot.url = "git+https://github.com/TimurSl/poctik-gif-bot";
    poctik-bot.inputs.nixpkgs.follows = "nixpkgs";
    telegram-automation-bot.url = "github:TimurSl/tiktok-downloader-bot";
    telegram-automation-bot.inputs.nixpkgs.follows = "nixpkgs";
    larpdhqdotorg.url = "git+https://codeberg.org/larpdHQ/larpdhqdotorg";
    larpdhqdotorg.flake = false;
    cool-ruby-pug.url = "git+ssh://git@codeberg.org/melvi/cool-ruby-pug.git";
    shulte-game.url = "git+https://codeberg.org/melvi/shulte-game-web";
    shulte-game.flake = false;
    proftpd-flake.url = "git+https://codeberg.org/melvi/satori-ftp";
    proftpd-flake.inputs.nixpkgs.follows = "nixpkgs";
    mailserver.url = "gitlab:simple-nixos-mailserver/nixos-mailserver";
    fireshare.url = "git+https://github.com/TimurSl/fireshare";
    mdgh.url = "git+https://codeberg.org/melvi/marisa-declarative-game-host";
    wikijs.url = "git+https://codeberg.org/melvi/wikijsfork";
    ttvdropbot.url = "git+https://codeberg.org/melvi/ttvdropminer";
    lore.url = "github:TimurSl/lore-nixxed";
    authentik-nix.url = "github:nix-community/authentik-nix";
    erinerin.url = "git+https://codeberg.org/melvi/helpmeerin";
    hermes-agent.url = "github:NousResearch/hermes-agent";
    lavis.url = "github:TimurSl/lavis-nix";
    newsbot.url = "git+https://codeberg.org/melvi/gooood-morning-night-city-bot";
    patchouli.url = "git+https://codeberg.org/melvi/patchouli-deployment";
    lavis-extensions.url = "github:TimurSl/lavis-extensions";
    hartmanns-youkai-girl-bot.url = "git+ssh://git@codeberg.org/melvi/hartmanns-youkai-girl-bot.git";
    satori-komeji-fraud-bot.url = "git+ssh://git@codeberg.org/melvi/satori-komeji-fraud-bot.git";
    ai-suite.url = "git+https://codeberg.org/melvi/aisuite";
    larpotvorets.url = "git+https://codeberg.org/melvi/larpotvorets";
    dota-voice-bot.url = "git+https://codeberg.org/melvi/dotasoundpadbot";
    opendub-online.url = "github:TimurSl/opendub";
    opendub-online.inputs.nixpkgs.follows = "nixpkgs";
    webmaze.url = "github:TimurSl/webmaze";
    unigif.url = "github:TimurSl/unigif";
    pufferpanel.url = "github:TimurSl/pufferpanel";
    pufferpanel.inputs.nixpkgs.follows = "nixpkgs";
    calagopus.url = "github:calagopus/nix";
    fallout-tabletop-hub.url = "github:ArtemSl1nko/fallout-tabletop-hub";
    fallout-tabletop-hub.inputs.nixpkgs.follows = "nixpkgs";
    kbzhu-tracker.url = "github:ArtemSl1nko/kbzhu-tracker";
    kbzhu-tracker.flake = false;
    papich-tts.url = "github:TimurSl/papich-donaty-discord-tts";
    papich-tts.inputs.nixpkgs.follows = "nixpkgs";
    junta.url = "github:TimurSl/junta";
    junta.inputs.nixpkgs.follows = "nixpkgs";
    vyborka.url = "github:TimurSl/vyborka";
    vyborka.inputs.nixpkgs.follows = "nixpkgs";
    domashki-bot.url = "path:./DOMASHKI-BOT";
    domashki-bot.inputs.nixpkgs.follows = "nixpkgs";
    kartograf.url = "github:TimurSl/claude-vibecoded-game-2";
    kartograf.flake = false;
  };

  outputs = {
    self,
    agenix,
    nixpkgs,
    cool-pug-bot,
    larp-fm,
    lasttg,
    because-bot,
    poctik-bot,
    telegram-automation-bot,
    larpdhqdotorg,
    cool-ruby-pug,
    shulte-game,
    proftpd-flake,
    mailserver,
    fireshare,
    mdgh,
    wikijs,
    ttvdropbot,
    lore,
    authentik-nix,
    erinerin,
    hermes-agent,
    lavis,
    newsbot,
    patchouli,
    lavis-extensions,
    hartmanns-youkai-girl-bot,
    satori-komeji-fraud-bot,
    ai-suite,
    larpotvorets,
    dota-voice-bot,
    opendub-online,
    webmaze,
    unigif,
    pufferpanel,
    calagopus,
    fallout-tabletop-hub,
    kbzhu-tracker,
    papich-tts,
    junta,
    vyborka,
    domashki-bot,
    ...
  } @ inputs: let
    system = "x86_64-linux";
    customLib = import ./lib/default.nix {lib = nixpkgs.lib;};
  in {
    formatter.${system} = nixpkgs.legacyPackages.${system}.alejandra;

    hydraJobs.pussy = self.nixosConfigurations.pussy.config.system.build.toplevel;

    nixosConfigurations.pussy = nixpkgs.lib.nixosSystem {
      inherit system;
      modules = [
        agenix.nixosModules.default
        cool-pug-bot.nixosModules.default
        larp-fm.nixosModules.default
        lasttg.nixosModules.default
        because-bot.nixosModules.default
        poctik-bot.nixosModules.default
        telegram-automation-bot.nixosModules.default
        cool-ruby-pug.nixosModules.default
        proftpd-flake.nixosModules.proftpd
        mailserver.nixosModules.default
        fireshare.nixosModules.default
        mdgh.nixosModules.marisa-game-host
        wikijs.nixosModules.default
        ttvdropbot.nixosModules.default
        lore.nixosModules.lore
        lore.nixosModules.lore-server
        lore.nixosModules.lore-auth-bridge
        authentik-nix.nixosModules.default
        erinerin.nixosModules.default
        hermes-agent.nixosModules.default
        lavis.nixosModules.default
        newsbot.nixosModules.default
        patchouli.nixosModules.default
        hartmanns-youkai-girl-bot.nixosModules.default
        satori-komeji-fraud-bot.nixosModules.default
        ai-suite.nixosModules.default
        larpotvorets.nixosModules.default
        dota-voice-bot.nixosModules.default
        opendub-online.nixosModules.default
        webmaze.nixosModules.default
        unigif.nixosModules.default
        pufferpanel.nixosModules.default
        calagopus.nixosModules.default
        fallout-tabletop-hub.nixosModules.default
        papich-tts.nixosModules.default
        junta.nixosModules.default
        vyborka.nixosModules.default
        domashki-bot.nixosModules.default

        ({pkgs, ...}: {
          environment.systemPackages = [
            agenix.packages.${system}.default
          ];
          nixpkgs.overlays = [
            mdgh.overlays.minecraft
            lore.overlays.default
            pufferpanel.overlays.default  

            (final: prev: {
              p4d = prev.p4d.overrideAttrs (_old: {
                src = final.fetchurl {
                  url = "https://ftp.perforce.com/perforce/r23.1/bin.linux26x86_64/helix-core-server.tgz";
                  sha256 = "13wp18v54aabaw3h7xghvzv0h1wj3y3h61bdqki3lpmnb81fgk1v";
                };
              });
            })

            (final: prev: {
              steamcmd = prev.steamcmd.overrideAttrs (_: {
                src = prev.fetchurl {
                  url = "https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz";
                  hash = "sha256-zr8ARr/QjPRdprwJSuR6o56/QVXl7eQTc7V5uPEHHnw=";
                };
              });
            })
          ];
        })

        ./configuration.nix
        {system.configurationRevision = self.rev or self.dirtyRev or null;}
      ];
      specialArgs = {
        inherit inputs;
        inherit cool-pug-bot larpdhqdotorg shulte-game mdgh lavis newsbot hartmanns-youkai-girl-bot lavis-extensions unigif kbzhu-tracker;
        lib = nixpkgs.lib // {inherit (customLib) nginx sshKeys systemUser;};
      };
    };
  };
}
