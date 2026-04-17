{ config,  ... }:
{
	services.larpfm = {
	  enable = true;
	  port = 5000;
	  user  = "larpfm";
	  group = "larpfm";
	  secretKeyFile = config.age.secrets."larpfm-secret".path;
	};

	age.secrets."larpfm-secret" = {
	  file = ../secrets/larpfm.secret.age;
	  owner = "larpfm";
	  mode  = "0400";
	};

}
