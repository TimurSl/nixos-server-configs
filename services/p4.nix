{pkgs, ...}: let
  user = "perforce";
in {
  environment.systemPackages = with pkgs; [
    p4d
    p4
  ];

  users.users.${user} = {
    isSystemUser = true;
    group = user;
    home = "/var/lib/${user}";
    createHome = true;
  };

  users.groups.${user} = {};

  systemd.tmpfiles.rules = [
    "d /var/lib/${user} 0755 ${user} ${user} -"
  ];

  systemd.services.p4d = {
    description = "Perforce Helix Core Server";
    after = ["network.target"];
    wantedBy = ["multi-user.target"];

    serviceConfig = {
      Type = "simple";
      User = user;
      Group = user;

      ExecStart = ''
        ${pkgs.p4d}/bin/p4d \
          -r /var/lib/perforce \
          -p 1666 \
          -L log \
          -J journal
      '';

      Restart = "always";
    };
  };

  networking.firewall.allowedTCPPorts = [1666];
}
