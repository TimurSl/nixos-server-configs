{config,pkgs,...}:
{
	services.netbird.clients.netbird = {
	    autoStart = true;
		port = 1488;

		login = {
		    enable = true;
		    setupKeyFile = config.age.secrets.netbird-setup-key.path;
	  	};

	  	user = {
	  	      name = "netbird";
	  	      group = "netbird";
  	    };
  	};

  	age.secrets."netbird-setup-key" = {
  			file = ../secrets/yarosh.netbird.setup.key.age;
  			owner = "netbird";
    		group = "netbird";
      		mode = "0400";
  	};
	environment.systemPackages = with pkgs; [
	  netbird
	];
}
