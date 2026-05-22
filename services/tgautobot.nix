{config,...}:
let 
guser = "tgautobot";
ggroup = "tgautobot";
in
{
	services.telegram-automation-bot = {
	            enable = true;
	            tokenFile = config.age.secrets."tgautobot-env".path;
	            workDir = "/var/lib/telegram-automation-bot";
	            downloadDir = "/var/lib/telegram-automation-bot/downloads";
	            databasePath = "/var/lib/telegram-automation-bot/bot.sqlite3";
	            cacheChatId = "-5277301573";
	            cookiesFile = config.age.secrets."tgautobot-c".path;
	            user = guser;
	            group = ggroup;
	          };

	          age.secrets."tgautobot-env" = {
	            file = ../secrets/tguatobot.env.age;
	            owner = guser;
	            mode = "0400";
	          };

	          age.secrets."tgautobot-c" = {
	              file = ../secrets/tgautobot.c.age;
	              owner = guser;
	              mode = "0400";
	            };
	          

}
