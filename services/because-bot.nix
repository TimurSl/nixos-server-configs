{config,...}:
let
  user = "because-bot";
  group = "because-bot";
in

{
	services.because-bot = {
	    enable = true;
	    environmentFile = config.age.secrets."${user}-env".path;
	    inherit user group;
	    user = user;
	    group = group;
	  };

	  age.secrets."${user}-env" = {
	    file = ../secrets/becausebot.env.age;
	    owner = user;
	    mode = "0400";
	  };

}
