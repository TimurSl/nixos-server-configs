# Сборочный сервер: Hydra (CI), Harmonia (binary cache) и remote builder для ПК.
# Всё доступно только через WireGuard (wg0, 10.77.0.0/24):
#   Hydra  — http://10.77.0.1:3300
#   Кэш    — http://10.77.0.1:5050
#   Сборка — ssh-ng://builder@10.77.0.1:2267 (ключ только для nix-daemon)
{
  config,
  lib,
  pkgs,
  ...
}: let
  hydraPort = 3300;
  cachePort = 5050;

  # Публичная часть /root/.ssh/nix-builder с ПК (spice-must-flow).
  # Пока пусто — удалённая сборка выключена, кэш и Hydra работают.
  builderKey = "";

  # Ключ подписи кэша генерируется на сервере при первом запуске и в git не попадает.
  cacheKeyDir = "/var/lib/nix-cache-key";
  cacheKeyName = "pussy-cache-1";

  # Сервер собирает и чужие пакеты для ПК (CUDA, Hyprland), поэтому ему нужны
  # те же кэши, что и ПК, иначе он будет собирать из исходников то, что можно скачать.
  extraCaches = {
    "https://nix-community.cachix.org" = "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=";
    "https://cache.nixos-cuda.org" = "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=";
    "https://cuda-maintainers.cachix.org" = "cuda-maintainers.cachix.org-1:0dq3bujKpuEPMCX6U4WylrUDZ9JyUG0VpVZa7CNfq5E=";
    "https://numtide.cachix.org" = "numtide.cachix.org-1:2ps1kLBUWjxIneOy1Ik6cQjb41X0iXVXeHigGmycPPE=";
    "https://ai.cachix.org" = "ai.cachix.org-1:N9dzRK+alWwoKXQlnn0H6aUx0lU/mspIoz8hMvGvbbc=";
    "https://vicinae.cachix.org" = "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc=";
    "https://hyprland.cachix.org" = "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc=";
  };

  # 12 ядер / 48 ГБ сейчас. После апгрейда 24.11 (14 / 72): maxJobs = 4, памяти больше.
  maxJobs = 3;
  coresPerJob = 4;
  buildFeatures = ["big-parallel" "benchmark"];
in {
  ### Hydra

  services.hydra = {
    enable = true;
    hydraURL = "http://10.77.0.1:${toString hydraPort}";
    notificationSender = "hydra@zenisoft.net.ua";
    port = hydraPort;
    useSubstitutes = true;
    # ГБ свободного места, ниже которых Hydra перестаёт брать задачи.
    minimumDiskFree = 30;
    minimumDiskFreeEvaluator = 10;
    extraConfig = ''
      # Конфиг ПК с home-manager и hyprstack тяжёлый, 4 ГБ по умолчанию мало.
      evaluator_max_memory_size = 8192
      max_concurrent_evals = 1
      max_output_size = 4294967296
    '';
  };

  # Hydra собирает на этом же сервере. /etc/nix/machines читает только Hydra:
  # обычные сборки на сервере (nh, patchouli) идут через nix-daemon, как раньше.
  nix.buildMachines = [
    {
      hostName = "localhost";
      protocol = null;
      system = "x86_64-linux";
      inherit maxJobs;
      supportedFeatures = buildFeatures;
    }
  ];

  # Hydra ходит в PostgreSQL как hydra-queue-runner / hydra-www под ролью hydra
  # (peer map=hydra). Строка `local all all peer` из system/postgresql.nix стоит
  # в pg_hba раньше правила модуля Hydra и отбивала бы эти подключения, поэтому
  # то же правило дублируем в самое начало.
  services.postgresql.authentication = lib.mkBefore ''
    local all hydra peer map=hydra
  '';

  ### Nix: сборки не мешают сервисам

  nix.settings = {
    max-jobs = maxJobs;
    cores = coresPerJob;
    trusted-users = ["root" "builder"];

    extra-substituters = lib.attrNames extraCaches;
    extra-trusted-public-keys = lib.attrValues extraCaches;

    # Hydra вычисляет флейки в restricted mode. Входы бывают с github, gitlab,
    # codeberg (https и ssh) и flakehub (determinate у ПК).
    allowed-uris = ["github:" "gitlab:" "git+https://" "git+ssh://" "https://"];
  };

  # Майнкрафт, боты и Jellyfin важнее компиляции: сборки получают только
  # свободное процессорное время и диск.
  nix.daemonCPUSchedPolicy = "idle";
  nix.daemonIOSchedClass = "idle";
  systemd.services.nix-daemon.serviceConfig = {
    MemoryHigh = "24G";
    MemoryMax = "32G";
  };

  # Своп был не настроен. Без него линковка AyuGram/CUDA может вызвать OOM у сервисов.
  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };

  ### Binary cache (Harmonia раздаёт /nix/store сервера)

  systemd.services.nix-cache-keygen = {
    description = "Generate the binary cache signing key";
    wantedBy = ["multi-user.target"];
    before = ["harmonia.service"];
    requiredBy = ["harmonia.service"];
    path = [config.nix.package];
    serviceConfig.Type = "oneshot";
    script = ''
      install -d -m 0755 ${cacheKeyDir}
      if [ ! -s ${cacheKeyDir}/secret ]; then
        umask 077
        nix --extra-experimental-features nix-command key generate-secret \
          --key-name ${cacheKeyName} > ${cacheKeyDir}/secret
      fi
      nix --extra-experimental-features nix-command key convert-secret-to-public \
        < ${cacheKeyDir}/secret > ${cacheKeyDir}/public
      chmod 0644 ${cacheKeyDir}/public
    '';
  };

  services.harmonia.cache = {
    enable = true;
    signKeyPaths = ["${cacheKeyDir}/secret"];
    settings = {
      bind = "[::]:${toString cachePort}";
      # Выше, чем у cache.nixos.org (40): ПК сначала спрашивает свой сервер.
      priority = 30;
    };
  };

  ### Remote builder для ПК

  users.users.builder = lib.systemUser.mkSystemUser "builder" {
    # ssh запускает принудительную команду через shell пользователя, nologin её сломает.
    useDefaultShell = true;
    openssh.authorizedKeys.keys = lib.optional (builderKey != "")
      # Ключ умеет только говорить с nix-daemon: ни shell, ни форвардинга.
      ''restrict,command="${config.nix.package}/bin/nix-daemon --stdio" ${builderKey}'';
  };
  users.groups.builder = {};

  ### Доступ только из WireGuard

  networking.firewall.extraInputRules = ''
    iifname "wg0" ip saddr 10.77.0.0/24 tcp dport { ${toString hydraPort}, ${toString cachePort} } accept
  '';
}
