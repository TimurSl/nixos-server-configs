{ ... }:
{
  services.openssh.ports = [ 2267 ];

  services.openssh.settings = {
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
    PermitRootLogin = "no";
    UsePAM = false;
  };

  users.users."licking".openssh.authorizedKeys.keys = [
  ];

  users.users."shulteweb".openssh.authorizedKeys.keys = [
  ];
}
