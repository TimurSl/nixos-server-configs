{ lib, ... }:
{
  services.openssh.ports = [ 2267 ];

  services.openssh.settings = {
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
    PermitRootLogin = "no";
    UsePAM = false;
  };

  users.users."licking".openssh.authorizedKeys.keys = lib.sshKeys.melviKeys;

  users.users."shulteweb".openssh.authorizedKeys.keys = lib.sshKeys.melviKeys;
}
