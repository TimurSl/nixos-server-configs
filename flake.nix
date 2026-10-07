{
  description = "NixOS configuration";

  inputs = {
    agenix.url = "github:ryantm/agenix";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    larp-fm.url = "git+https://codeberg.org/larpdHQ/larp.fm";
    cool-pug-bot.url = "git+https://codeberg.org/melvi/cool-pug-telegram-bot-remastered";
    lasttg.url = "git+https://codeberg.org/larpdHQ/lastTG";
    because-bot.url = "git+https://codeberg.org/melvi/because-bot";
    poctik-bot.url = "git+https://github.com/TimurSl/poctik-gif-bot";
    telegram-automation-bot.url = "git+https://codeberg.org/melvi/telegram-guest-automation-bot";
    larpdhqdotorg.url = "git+https://codeberg.org/larpdHQ/larpdhqdotorg";
    larpdhqdotorg.flake = false;
    cool-ruby-pug.url = "git+ssh://git@codeberg.org/melvi/cool-ruby-pug.git";
    shulte-game.url = "git+https://codeberg.org/melvi/shulte-game-web";
    shulte-game.flake = false;
    proftpd-flake.url = "git+https://codeberg.org/melvi/satori-ftp";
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
    awesome-nixos-dsh.url = "git+https://codeberg.org/melvi/awesome-nixos-dsh.git?ref=main";
    dsh-kanban = {
      url = "github:isolat-3k/dsh-kanban/d69f368e81289422a4d99c5da7ffb342e1f90a84";
      flake = false;
    };
    dsh-jev-plugin = {
      url = "github:RaulLazaro/dsh-jev-plugin/0c2dd315a7e4ba85cad638c041985941f088487c";
      flake = false;
    };
    larpotvorets.url = "git+https://codeberg.org/melvi/larpotvorets";
    dota-voice-bot.url = "git+https://codeberg.org/melvi/dotasoundpadbot";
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
    awesome-nixos-dsh,
    dsh-kanban,
    dsh-jev-plugin,
    larpotvorets,
    dota-voice-bot,
    ...
  }: let
    system = "x86_64-linux";
    customLib = import ./lib/default.nix {lib = nixpkgs.lib;};
  in {
    formatter.${system} = nixpkgs.legacyPackages.${system}.alejandra;

    checks.${system} = let
      host = self.nixosConfigurations.pussy.config;
      pkgs = nixpkgs.legacyPackages.${system};
      jev = builtins.head (
        builtins.filter (plugin: nixpkgs.lib.hasPrefix "dsh-jev-plugin-" plugin.package.name) host.services.deepseek-harness.plugins
      );
      subscriptions = builtins.head (
        builtins.filter (plugin: nixpkgs.lib.hasPrefix "dsh-plugin-subscriptions-" plugin.package.name) host.services.deepseek-harness.plugins
      );
      kanban = builtins.head (
        builtins.filter (plugin: nixpkgs.lib.hasPrefix "dsh-kanban-" plugin.package.name) host.services.deepseek-harness.plugins
      );
    in {
      dsh-kanban-compat =
        pkgs.runCommand "dsh-kanban-compat" {
          nativeBuildInputs = [pkgs.nodejs_24];
        } ''
          node ${./tests/dsh-kanban-compat.mjs} ${kanban.package}
          touch "$out"
        '';

      dsh-subscriptions-compat =
        pkgs.runCommand "dsh-subscriptions-compat" {
          nativeBuildInputs = [pkgs.nodejs_24];
        } ''
          node ${./tests/dsh-subscriptions-compat.mjs} \
            ${subscriptions.package} ${host.services.deepseek-harness.package}
          touch "$out"
        '';

      dsh-jev-compat =
        pkgs.runCommand "dsh-jev-compat" {
          nativeBuildInputs = [pkgs.bash pkgs.coreutils pkgs.nodejs_24];
        } ''
          bash ${./tests}/dsh-jev-compat.sh \
            ${jev.package} \
            ${host.services.deepseek-harness.package}/libexec/dsh/node_modules \
            ${pkgs.nodejs_24}/bin/node
          touch "$out"
        '';

      dsh-plugin-runtime-deps =
        pkgs.runCommand "dsh-plugin-runtime-deps" {
          nativeBuildInputs = [pkgs.bash];
        } ''
          bash ${./tests}/dsh-plugin-runtime-deps.sh \
            ${host.services.deepseek-harness.declarativePlugins.assets}
          touch "$out"
        '';
    };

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
        awesome-nixos-dsh.nixosModules.default
        larpotvorets.nixosModules.default
        dota-voice-bot.nixosModules.default

        ({pkgs, ...}: {
          environment.systemPackages = [
            agenix.packages.${system}.default
          ];
          nixpkgs.overlays = [
            mdgh.overlays.minecraft
            lore.overlays.default

            (final: prev: {
              p4d = prev.p4d.overrideAttrs (_old: {
                src = final.fetchurl {
                  url = "https://ftp.perforce.com/perforce/r23.1/bin.linux26x86_64/helix-core-server.tgz";
                  sha256 = "13wp18v54aabaw3h7xghvzv0h1wj3y3h61bdqki3lpmnb81fgk1v";
                };
              });
            })
          ];
        })

        ./configuration.nix
      ];
      specialArgs = {
        inherit cool-pug-bot larpdhqdotorg shulte-game mdgh lavis newsbot hartmanns-youkai-girl-bot lavis-extensions awesome-nixos-dsh dsh-kanban dsh-jev-plugin;
        lib = nixpkgs.lib // {inherit (customLib) nginx sshKeys systemUser;};
      };
    };
  };
}
