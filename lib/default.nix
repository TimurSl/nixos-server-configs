{ lib }:
rec {
  nginx = import ./nginx.nix { inherit lib; };
  systemUser = import ./system-user.nix { inherit lib; };
  sshKeys = import ./ssh-keys.nix { inherit lib; };
}
