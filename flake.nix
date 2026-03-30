{
  description = "NixOS configuration";

  inputs = {
    agenix.url = "github:ryantm/agenix";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, agenix, nixpkgs, ... }:
    let
      system = "x86_64-linux";
    in
    {
      nixosConfigurations.pidorserver = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          agenix.nixosModules.default

          ({ pkgs, ... }: {
            environment.systemPackages = [
              agenix.packages.${system}.default
            ];
          })
                    
          ./configuration.nix
        ];
      };
    };
}
