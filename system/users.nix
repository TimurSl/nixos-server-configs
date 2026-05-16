{
  config,
  lib,
  pkgs,
  ...
}: {
  users.users.licking = {
    isNormalUser = true;
    extraGroups = ["wheel" "docker"];
    packages = with pkgs; [
      tree
      git
      micro
    ];
  };
}
