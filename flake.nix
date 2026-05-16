{
  description = "NixOS configuration";

  inputs = {
    agenix.url = "github:ryantm/agenix";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    larp-fm.url = "git+https://codeberg.org/larpdHQ/larp.fm";
    cool-pug-bot.url = "git+https://codeberg.org/melvi/cool-pug-telegram-bot-remastered";
    lasttg.url = "git+https://codeberg.org/larpdHQ/lastTG";
    because-bot.url = "git+https://codeberg.org/melvi/because-bot";
  };

  outputs = {
    self,
    agenix,
    nixpkgs,
    cool-pug-bot,
    larp-fm,
    lasttg,
    because-bot,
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

        ./lib/flake-cd.nix

        ({pkgs, ...}: {
          environment.systemPackages = [
            agenix.packages.${system}.default
          ];
        })

        ./configuration.nix
      ];
      specialArgs = {
        inherit cool-pug-bot;
        lib = nixpkgs.lib // {inherit (customLib) nginx sshKeys systemUser;};
      };
    };
  };
}
