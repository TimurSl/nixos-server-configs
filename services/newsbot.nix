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

  # The encrypted file is intentionally managed separately; no token value is
  # stored in this Nix module.
  age.secrets."patchouli-newsbot-token" = {
    file = ../secrets/patchouli-newsbot.token.age;
    mode = "0400";
  };

  services.newsbot = {
    enable = true;
    package = newsbot.packages.${pkgs.system}.default;
    codexPackage = pkgs.codex;
    environmentFile = config.age.secrets."newsbot-env".path;

    settings = {
      adminUserIds = [999034568];
      retentionDays = 30;

      providers.codex = {
        kind = "codex_subscription";
        model = "gpt-5.6-luna-low";
      };

      providers.openai = {
        kind = "openai_compatible";
        model = "gpt-5-nano";
      };

      groups = [
        {
          sourceChatId = -1003086348774;
          targetChatId = -1003086348774;
          targetThreadId = null;
          providerChain = ["openai"];
          language = "ru";
          timeZone = "Europe/Kyiv";
          publishTime = "09:00";
          opening = "Доброе утро, Найт-Сити!";
          closing = "С вами, как всегда, был Стэн. Впереди новый день в городе мечты!";
        }
        {
          sourceChatId = -1003017627421;
          targetChatId = -1003017627421;
          targetThreadId = null;
          providerChain = ["openai"];
          language = "ru";
          timeZone = "Europe/Kyiv";
          publishTime = "09:00";
          opening = "Доброе утро, мікроволнівка!";
          closing = "С вами, как всегда, был Стэн. СУКА ВЕРНИТЕ В МИКРОВОЛНИВКУ";
        }

      ];
    };
  };

  services.patchouli = {
    enable = true;

    instances.newsbot = {
      flakePath = "/etc/nixos";
      flakeRef = "/etc/nixos#pussy";
      user = "root";
      inputs = ["newsbot"];
      dates = "daily";
      push = false;
    };

    webhook = {
      enable = true;
      host = "127.0.0.1";
      port = 8788;
      path = "/patchouli";

      projects.newsbot = {
        tokenFile = config.age.secrets."patchouli-newsbot-token".path;
        instance = "newsbot";
      };
    };
  };
}
