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
    ...
  }: let
    system = "x86_64-linux";
    customLib = import ./lib/default.nix {lib = nixpkgs.lib;};
  in {
    formatter.${system} = nixpkgs.legacyPackages.${system}.alejandra;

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

        ./lib/flake-cd.nix

        ({pkgs, ...}: {
          environment.systemPackages = [
            agenix.packages.${system}.default
          ];
          nixpkgs.overlays = [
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
        inherit cool-pug-bot larpdhqdotorg;
        lib = nixpkgs.lib // {inherit (customLib) nginx sshKeys systemUser;};
      };
    };
  };
}
