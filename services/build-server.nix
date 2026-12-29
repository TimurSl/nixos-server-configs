{
  config,
  lib,
  pkgs,
  ...
}: let
  hydraPort = 3300;
  cachePort = 5050;

  # The defaults clash with other services here: 8080 is the game panel and
  # 50051 lies inside the FTP passive range.
  queueRestPort = 3302;
  queueGrpcPort = 3303;
  queueSockets = ["hydra-queue-runner-rest" "hydra-queue-runner-grpc"];

  builderKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM1Z9XKMGmTXyGwvLvA9aLvF3hnJiMZt/EjQO8bkqaA3 root@spice-must-flow";

  cacheKeyDir = "/var/lib/nix-cache-key";
  cacheKeyName = "pussy-cache-1";

  extraCaches = {
    "https://nix-community.cachix.org" = "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=";
    "https://cache.nixos-cuda.org" = "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=";
    "https://numtide.cachix.org" = "numtide.cachix.org-1:2ps1kLBUWjxIneOy1Ik6cQjb41X0iXVXeHigGmycPPE=";
    "https://ai.cachix.org" = "ai.cachix.org-1:N9dzRK+alWwoKXQlnn0H6aUx0lU/mspIoz8hMvGvbbc=";
    "https://vicinae.cachix.org" = "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc=";
    "https://calagopus-nix.cachix.org" = "calagopus-nix.cachix.org-1:KnwFwKiw7rgY2depzwWWiPmLdW1gL5DfZKNTcUcB0oo=";
    "https://hyprland.cachix.org" = "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc=";
  };

  maxJobs = 3;
  coresPerJob = 4;
  buildFeatures = ["big-parallel" "benchmark"];
in {

  services.hydra = {
    enable = true;
    hydraURL = "http://10.77.0.1:${toString hydraPort}";
    notificationSender = "hydra@zenisoft.net.ua";
    port = hydraPort;
    useSubstitutes = true;
    minimumDiskFree = 30;
    minimumDiskFreeEvaluator = 10;
    evaluatorSettings.max_concurrent_evals = 1;
    queueRunner = {
      rest.port = queueRestPort;
      grpc.port = queueGrpcPort;
      settings.maxOutputSize = 4294967296;
    };
    extraConfig = ''
      evaluator_max_memory_size = 8192
    '';
  };

  # Hydra no longer builds through nix.buildMachines. Without this agent the
  # queue is never worked off, not even for builds on this very machine.
  services.hydra-builder = {
    enable = true;
    queueRunnerAddr = "http://[::1]:${toString queueGrpcPort}";
    settings = {
      inherit maxJobs;
      buildCores = coresPerJob;
      supportedFeatures = buildFeatures;
    };
  };

  # The queue runner gets its ports from socket units, and NixOS leaves a
  # changed .socket alone on switch: the old port stays open. Naming the sockets
  # here makes a port change restart them together with the runner.
  systemd.services.hydra-queue-runner = {
    wants = ["hydra-builder.service"];
    restartTriggers = map toString [queueRestPort queueGrpcPort];
    serviceConfig.Sockets = map (s: "${s}.socket") queueSockets;
  };

  # When hydra-check-space stops the runner, close its ports too. Otherwise the
  # next request (Builder UI polls every few seconds) would start it again.
  systemd.sockets = lib.genAttrs queueSockets (_: {
    partOf = ["hydra-queue-runner.service"];
  });

  systemd.services.hydra-builder = {
    partOf = ["hydra-queue-runner.service"];
    wants = ["hydra-queue-runner-grpc.socket"];
    after = ["hydra-queue-runner-grpc.socket" "hydra-queue-runner.service"];
  };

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

  nix.settings.keep-outputs = lib.mkForce false;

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
