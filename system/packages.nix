{
  config,
  lib,
  pkgs,
  ...
}: {
  environment.systemPackages = with pkgs; [
    vim
    wget
    curl
    fastfetch
    ffmpeg
    imagemagick
    ripgrep
    zoxide
    eza
    cloc
  ];
}
