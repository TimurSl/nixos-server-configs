{config, ...}: {
  # Discord donation-style TTS bot ("Бот Максим" & co).
  # Source: https://github.com/TimurSl/papich-donaty-discord-tts
  services.papich-tts = {
    enable = true;
    # The module passes this file in with systemd LoadCredential, so it can
    # stay root-only (the service itself runs as a DynamicUser).
    discordTokenFile = config.age.secrets."papich-tts-token".path;
    # Extra secrets as KEY=value lines: STREAMELEMENTS_TOKEN (Бот Максим),
    # optionally AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY, YANDEX_API_KEY, ...
    environmentFile = config.age.secrets."papich-tts-env".path;
    settings = {
      default_language = "ru";
      default_voice = "polly:Maxim";
      fallback_voices = ["edge:ru-RU-DmitryNeural" "piper:ru_RU-irina-medium" "gtts:translate" "espeak:m1"];
      piper.voices = ["ru_RU-irina-medium" "ru_RU-denis-medium" "ru_RU-dmitri-medium" "ru_RU-ruslan-medium"];
      silero.model = "v4_ru";
    };
  };

  age.secrets."papich-tts-token" = {
    file = ../secrets/papich-tts.token.age;
    mode = "0400";
  };

  # Read by systemd as root before the DynamicUser starts, so root-only is fine.
  age.secrets."papich-tts-env" = {
    file = ../secrets/papich-tts.env.age;
    mode = "0400";
  };
}
