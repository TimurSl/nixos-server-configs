{
  config,
  lib,
  pkgs, 
  inputs,
  ...
}: let
  # Optional: KEY=value lines with STREAMELEMENTS_TOKEN (Бот Максим) and
  # optionally AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY, YANDEX_API_KEY, ...
  # Used as soon as the file exists (agenix -e secrets/papich-tts.env.age).
  envSecret = ../secrets/papich-tts.env.age;
  hasEnv = builtins.pathExists envSecret;
in {
  # Discord donation-style TTS bot ("Бот Максим" & co).
  # Source: https://github.com/TimurSl/papich-donaty-discord-tts
  services.papich-tts = {
    enable = true;
    # The module passes this file in with systemd LoadCredential, so it can
    # stay root-only (the service itself runs as a DynamicUser).
    package =
          (inputs.papich-tts.packages.${pkgs.stdenv.hostPlatform.system}.papich-tts.override {
            withSilero = config.services.papich-tts.withSilero;
          }).overrideAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              substituteInPlace src/papich_tts/engines/polly.py \
                --replace-fail 'headers["Authorization"] = f"Bearer {self.cfg.polly.streamelements_token}"' 'pass' \
                --replace-fail 'params = {"voice": voice.id, "text": chunk}' 'params = {"voice": voice.id, "text": chunk, "key": self.cfg.polly.streamelements_token or ""}'
            '';
          });
    discordTokenFile = config.age.secrets."papich-tts-token".path;
    environmentFile = lib.mkIf hasEnv config.age.secrets."papich-tts-env".path;
    settings = {
      default_language = "ru";
      default_voice = "polly:Maxim";
      fallback_voices = ["edge:ru-RU-DmitryNeural" "piper:ru_RU-irina-medium" "gtts:translate" "espeak:m1"];
      piper.voices = ["ru_RU-irina-medium" "ru_RU-denis-medium" "ru_RU-dmitri-medium" "ru_RU-ruslan-medium"];
      silero.model = "v4_ru";
    };
  };

  age.secrets =
    {
      "papich-tts-token" = {
        file = ../secrets/papich-tts.token.age;
        mode = "0400";
      };
    }
    # Read by systemd as root before the DynamicUser starts, so root-only is fine.
    // lib.optionalAttrs hasEnv {
      "papich-tts-env" = {
        file = envSecret;
        mode = "0400";
      };
    };
}
