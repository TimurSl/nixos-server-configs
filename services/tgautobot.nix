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
	            user = guser;
	            group = ggroup;
	          };

	          age.secrets."tgautobot-env" = {
	            file = ../secrets/tguatobot.env.age;
	            owner = "larpfm";
	            mode = "0400";
	          };

}
