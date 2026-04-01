{ config, libs, pkgs, ... }:
{
	environment.systemPackages = with pkgs; [
		perforce
	];

	users.users.perforce = {
	  isSystemUser = true;
	  group = "perforce";
	  home = "/var/lib/perforce";
	  createHome = true;
	};
	
	users.groups.perforce = {};

	systemd.tmpfiles.rules = [
	  "d /var/lib/perforce 0755 perforce perforce -"
	];

	systemd.services.p4d = {
	  description = "Perforce Helix Core Server";
	  after = [ "network.target" ];
	  wantedBy = [ "multi-user.target" ];
	
	  serviceConfig = {
	    Type = "simple";
	    User = "perforce";
	    Group = "perforce";
	
	    ExecStart = ''
	      ${pkgs.perforce}/bin/p4d \
	        -r /var/lib/perforce \
	        -p 1666 \
	        -L log \
	        -J journal
	    '';
	
	    Restart = "always";
	  };
	};

	networking.firewall.allowedTCPPorts = [ 1666 ];
}
