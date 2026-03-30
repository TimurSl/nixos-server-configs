{ config, lib, pkgs, inputs, ... }:
{
  environment.systemPackages = with pkgs; [
    vim
    wget
    curl
    fastfetch
    inputs.agenix.packages.${system}.default
  ];
}
