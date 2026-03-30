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
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFWBx6qGHUP8wCsT03IxURtQkEwgI6gZPas0lXavYT0H melvi@spice-must-flow"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII0ME9FOCiyzXbId59PS3sd6xi/leUoQRK7VhMQNbzAr"
  ];

  users.users."shulteweb".openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFWBx6qGHUP8wCsT03IxURtQkEwgI6gZPas0lXavYT0H melvi@spice-must-flow"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII0ME9FOCiyzXbId59PS3sd6xi/leUoQRK7VhMQNbzAr"
  ];
}
