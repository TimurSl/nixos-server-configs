{
  description = "NixOS configuration";

  inputs = {
    agenix.url = "github:ryantm/agenix";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
	larp-fm.url = "git+https://codeberg.org/larpdHQ/larp.fm";
    cool-pug-bot.url = "git+https://codeberg.org/melvi/cool-pug-telegram-bot-remastered";
   
  };

  outputs = { self, agenix, nixpkgs, cool-pug-bot, larp-fm, ... }:
    let
      system = "x86_64-linux";
    in
    {
      nixosConfigurations.pidorserver = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          agenix.nixosModules.default
          cool-pug-bot.nixosModules.default
          larp-fm.nixosModules.default
          ./modules/flake-cd.nix

          ({ pkgs, ... }: {
            environment.systemPackages = [
              agenix.packages.${system}.default
            ];
          })
                    
          ./configuration.nix
        ];
        specialArgs = { inherit cool-pug-bot; };
      };
    };
}
