{
  config,
  lib,
  pkgs,
  ...
}: let
  hydraPort = 3300;
  cachePort = 5050;

  builderKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM1Z9XKMGmTXyGwvLvA9aLvF3hnJiMZt/EjQO8bkqaA3 root@spice-must-flow";

  cacheKeyDir = "/var/lib/nix-cache-key";
  cacheKeyName = "pussy-cache-1";

  extraCaches = {
    "https://nix-community.cachix.org" = "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=";
    "https://cache.nixos-cuda.org" = "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=";
    "https://cuda-maintainers.cachix.org" = "cuda-maintainers.cachix.org-1:0dq3bujKpuEPMCX6U4WylrUDZ9JyUG0VpVZa7CNfq5E=";
    "https://numtide.cachix.org" = "numtide.cachix.org-1:2ps1kLBUWjxIneOy1Ik6cQjb41X0iXVXeHigGmycPPE=";
    "https://ai.cachix.org" = "ai.cachix.org-1:N9dzRK+alWwoKXQlnn0H6aUx0lU/mspIoz8hMvGvbbc=";
    "https://vicinae.cachix.org" = "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc=";
    "https://hyprland.cachix.org" = "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc=";
  };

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
    minimumDiskFree = 30;
    minimumDiskFreeEvaluator = 10;
    extraConfig = ''
      # Конфиг ПК с home-manager и hyprstack тяжёлый, 4 ГБ по умолчанию мало.
      evaluator_max_memory_size = 8192
      max_concurrent_evals = 1
      max_output_size = 4294967296
    '';
  };

  nix.buildMachines = [
    {
      hostName = "localhost";
      protocol = null;
      system = "x86_64-linux";
      inherit maxJobs;
      supportedFeatures = buildFeatures;
    }
  ];

  services.postgresql.authentication = lib.mkBefore ''
    local all hydra peer map=hydra
  '';

  nix.settings = {
    max-jobs = maxJobs;
    cores = coresPerJob;
    trusted-users = ["root" "builder"];

    extra-substituters = lib.attrNames extraCaches;
    extra-trusted-public-keys = lib.attrValues extraCaches;

    allowed-uris = ["github:" "gitlab:" "git+https://" "git+ssh://" "https://"];
  };

  nix.daemonCPUSchedPolicy = "idle";
  nix.daemonIOSchedClass = "idle";
  systemd.services.nix-daemon.serviceConfig = {
    MemoryHigh = "24G";
    MemoryMax = "32G";
  };

  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };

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
      priority = 30;
    };
  };

  users.users.builder = lib.systemUser.mkSystemUser "builder" {
    useDefaultShell = true;
    hashedPassword = "*";
    useDefaultShell = true;
    openssh.authorizedKeys.keys =
      lib.optional (builderKey != "")
      ''restrict,command="${config.nix.package}/bin/nix-daemon --stdio" ${builderKey}'';
  };
  users.groups.builder = {};

  networking.firewall.extraInputRules = ''
    iifname "wg0" ip saddr 10.77.0.0/24 tcp dport { ${toString hydraPort}, ${toString cachePort} } accept
  '';
}
