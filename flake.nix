{
  description = "NixOS configuration";

  inputs = {
    agenix.url = "github:ryantm/agenix";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, agenix, nixpkgs, inputs, ... }:
    let
      system = "x86_64-linux";
    in
    {
      nixosConfigurations.pidorserver = nixpkgs.lib.nixosSystem {
        inherit system inputs;
        modules = [
          agenix.nixosModules.default
          ./configuration.nix
        ];
      };
    };
}
