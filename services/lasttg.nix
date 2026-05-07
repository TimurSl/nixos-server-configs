{config,...}:
let 
	user = "lasttg";
in
{
	age.secrets."last-tg.env" = {
	    file = ../secrets/lasttg.env.age;
	    owner = user;
	    mode = "0400";
	  };

	services.lasttg = {
       enable = true;
       environmentFile = config.age.secrets."last-tg.env".path;
       timezone = "Europe/Kyiv";
     };
}
