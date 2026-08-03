{
  config,
  newsbot,
  pkgs,
  ...
}: {
  age.secrets."newsbot-env" = {
    file = ../secrets/newsbot.env.age;
    mode = "0400";
  };

  services.newsbot = {
    enable = true;
    package = newsbot.packages.${pkgs.system}.default.overrideAttrs (old: let
      oldPostPatch = old.postPatch or "";
    in {
      patches = (old.patches or []) ++ [./newsbot-fixes.patch];
      postPatch = oldPostPatch + ''
        substituteInPlace src/newsbot/app.py \
          --replace-fail '__import__("zoneinfo").zoneinfo.ZoneInfo' \
                         '__import__("zoneinfo").ZoneInfo'
      '';
    });
    codexPackage = pkgs.codex;
    environmentFile = config.age.secrets."newsbot-env".path;

    settings = {
      adminUserIds = [999034568];
      retentionDays = 30;

      providers.codex = {
        kind = "codex_subscription";
        model = "gpt-5.6-luna-low";
      };

      groups = [
        {
          sourceChatId = -1003086348774;
          targetChatId = -1003086348774;
          targetThreadId = null;
          providerChain = ["codex"];
          language = "ru";
          timeZone = "Europe/Kyiv";
          publishTime = "09:00";
          opening = "Доброе утро, Найт-Сити!";
          closing = "С вами, как всегда, был Стэн. Впереди новый день в городе мечты!";
        }
      ];
    };
  };
}
