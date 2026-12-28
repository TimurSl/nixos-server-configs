{
  config,
  lib,
  pkgs,
  ...
}: let
  port = 3301;
  wgIp = "10.77.0.1";
  cachePort = 5050;

  user = "builder-ui";
  stateDir = "/var/lib/${user}";
  passwordFile = "${stateDir}/hydra-password";

  hydra = config.services.hydra;
  queueRunner = hydra.queueRunner.rest;
  buildAgent = config.services.hydra-builder.settings;

  appConfig = pkgs.writeText "builder-ui.json" (builtins.toJSON {
    inherit port passwordFile;
    listenAddress = "0.0.0.0";
    indexHtml = "${./index.html}";

    hydraUrl = "http://127.0.0.1:${toString hydra.port}";
    hydraPublicUrl = hydra.hydraURL;
    queueRunnerUrl = "http://${queueRunner.address}:${toString queueRunner.port}";
    cacheLocalUrl = "http://127.0.0.1:${toString cachePort}";
    minimumDiskFree = hydra.minimumDiskFree;
    hydraUser = user;
    project = "inputs";
    projectDisplayName = "Builder inputs";
    autoInterval = 300;
    keepEvaluations = 3;

    cacheUrl = "http://${wgIp}:${toString cachePort}";
    cachePublicKeyFile = "/var/lib/nix-cache-key/public";
    builder = {
      host = wgIp;
      alias = "pussy-builder";
      user = "builder";
      port = lib.head config.services.openssh.ports;
      system = pkgs.stdenv.hostPlatform.system;
      inherit (buildAgent) maxJobs;
      features = buildAgent.supportedFeatures;
    };
  });
in {
  users.users.${user} = lib.systemUser.mkSystemUser user {};
  users.groups.${user} = {};

  systemd.services.builder-ui-hydra-user = {
    description = "Create the Hydra account used by Builder UI";
    wantedBy = ["multi-user.target"];
    requires = ["hydra-init.service"];
    after = ["hydra-init.service"];
    before = ["builder-ui.service"];
    path = [pkgs.coreutils pkgs.libargon2];
    environment = {
      HYDRA_DATABASE_URL = lib.replaceStrings ["%"] ["%%"] hydra.dbUrl;
      HYDRA_DATA = "/var/lib/hydra";
      HYDRA_CONFIG = "/var/lib/hydra/hydra.conf";
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      install -d -m 0700 -o ${user} -g ${user} ${stateDir}
      if [ ! -s ${passwordFile} ]; then
        (umask 077; tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 40 > ${passwordFile})
      fi
      chown ${user}:${user} ${passwordFile}
      chmod 0400 ${passwordFile}

      salt=$(tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 16)
      hash=$(tr -d '\n' < ${passwordFile} | argon2 "$salt" -id -t 3 -k 262144 -p 1 -l 16 -e)
      ${pkgs.util-linux}/bin/setpriv --reuid=hydra --regid=hydra --init-groups -- \
        ${hydra.package}/bin/hydra-create-user ${user} \
          --full-name "Builder UI" --password-hash "$hash" --role admin
    '';
  };

  systemd.services.builder-ui = {
    description = "Builder UI, a simple front-end for Hydra";
    wantedBy = ["multi-user.target"];
    requires = ["builder-ui-hydra-user.service"];
    after = ["network.target" "hydra-server.service" "hydra-queue-runner.service" "builder-ui-hydra-user.service"];
    serviceConfig = {
      User = user;
      Group = user;
      ExecStart = "${pkgs.python3}/bin/python3 ${./app.py} ${appConfig}";
      Restart = "on-failure";
      RestartSec = 5;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      NoNewPrivileges = true;
      ProtectKernelTunables = true;
      ProtectControlGroups = true;
      RestrictSUIDSGID = true;
    };
  };

  networking.firewall.extraInputRules = ''
    iifname "wg0" ip saddr 10.77.0.0/24 tcp dport ${toString port} accept
  '';
}
