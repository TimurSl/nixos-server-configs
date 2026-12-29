{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  domain = "panel.zenisoft.net.ua";
  panelPort = 8790;
  wingsPort = 8791;
  sftpPort = 2022;

  stateDir = "/var/lib/calagopus-wings";
  user = "calagopus";
  bridge = "calagopus_nw";

  # Taken from the flake instead of its overlay: the overlay would add packages
  # called just "panel" and "wings", and building against our nixpkgs would miss
  # their binary cache and compile everything.
  packages = inputs.calagopus.packages.${pkgs.stdenv.hostPlatform.system};

  # Wings hides the trash of a server behind an empty 4k tmpfs. Podman, unlike
  # Docker, first copies the directory into it, so one deleted file is enough to
  # keep the server from starting with "No space left on device". This hook takes
  # the copy option off that mount before the container is created.
  trashHook = pkgs.writeText "calagopus-trash.json" (builtins.toJSON {
    version = "1.0.0";
    hook = {
      path = lib.getExe pkgs.jq;
      args = [
        "jq"
        "-c"
        ''(.mounts[]? | select(.destination == "/home/container/.trash") | .options) -= ["tmpcopyup"]''
      ];
    };
    when.always = true;
    stages = ["precreate"];
  });
in {
  age.secrets."calagopus.env".file = ../secrets/calagopus.env.age;

  services.calagopus-panel = {
    enable = true;
    package = packages.panel;
    environmentFile = config.age.secrets."calagopus.env".path;
    bind = "127.0.0.1";
    port = panelPort;
    trustedProxies = ["127.0.0.1"];
    database.createLocally = true;
  };

  systemd.services.calagopus-panel = {
    after = ["postgresql.target"];
    # Browsers reach Wings through the panel, so the node needs no domain.
    environment.APP_ENABLE_WINGS_PROXY = "true";
    # Uploaded assets go to /var/lib/calagopus, which the module leaves read-only.
    serviceConfig.StateDirectory = lib.mkForce ["calagopus-panel" "calagopus"];
  };

  virtualisation.podman = {
    enable = true;
    # Containers get their DNS from the host over the bridge. The default rule
    # only covers interfaces called podman*.
    dns.interfaces = [bridge];
  };

  environment.etc."containers/oci/hooks.d/calagopus-trash.json".source = trashHook;
  virtualisation.containers.containersConf.settings.engine.hooks_dir = ["/etc/containers/oci/hooks.d"];

  # Podman only reads its hook directories when the service starts.
  systemd.services.podman.restartTriggers = [trashHook];

  users.users.${user} = {
    isSystemUser = true;
    group = user;
  };
  users.groups.${user} = {};

  # The Wings module of the flake runs it without root, but Wings has to chown
  # server files and set up firewall rules.
  #
  # Published game ports are forwarded to the container by Podman and never reach
  # the input chain of the NixOS firewall. A port is open while its server runs
  # and closes with it, nothing has to be added to networking.firewall.
  systemd.services.calagopus-wings = {
    description = "Calagopus Wings";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target" "calagopus-panel.service"];
    requires = ["podman.socket"];
    after = ["network-online.target" "podman.socket" "calagopus-panel.service"];
    restartTriggers = [trashHook];

    path = with pkgs; [
      nftables
      conntrack-tools
      iproute2
      e2fsprogs
      util-linux
      gzip
      unzip
      restic
    ];

    # Wings maps CALAGOPUS_* onto config.yml on every start. The file itself only
    # has to hold the node token, which it gets when it is paired with the panel.
    environment = {
      CALAGOPUS_API_HOST = "127.0.0.1";
      CALAGOPUS_API_PORT = toString wingsPort;
      CALAGOPUS_API_TRUSTED_PROXIES = builtins.toJSON ["127.0.0.1"];
      CALAGOPUS_SYSTEM_USERNAME = user;
      CALAGOPUS_SYSTEM_SFTP_BIND_PORT = toString sftpPort;
      CALAGOPUS_IGNORE_PANEL_WINGS_UPGRADES = "true";

      CALAGOPUS_DOCKER_SOCKET = "/run/podman/podman.sock";
      CALAGOPUS_DOCKER_CONTAINER_APPLY_SECCOMP = "false";
      CALAGOPUS_DOCKER_LOG_CONFIG_TYPE = "json-file";
      CALAGOPUS_DOCKER_FIREWALL_BACKEND = "nftables";

      # The default 172.18.0.0/16 is what Docker hands out first.
      CALAGOPUS_DOCKER_NETWORK_NAME = bridge;
      CALAGOPUS_DOCKER_NETWORK_MODE = bridge;
      CALAGOPUS_DOCKER_NETWORK_INTERFACE = "10.99.0.1";
      CALAGOPUS_DOCKER_NETWORK_INTERFACES_V4_SUBNET = "10.99.0.0/16";
      CALAGOPUS_DOCKER_NETWORK_INTERFACES_V4_GATEWAY = "10.99.0.1";
      CALAGOPUS_DOCKER_NETWORK_INTERFACES_V6_ENABLED = "false";
    };

    serviceConfig = {
      ExecStart = "${lib.getExe packages.wings} --config ${stateDir}/config.yml";
      Restart = "on-failure";
      RestartSec = "5s";
      # Servers keep running while Wings restarts.
      KillMode = "process";
      LimitNOFILE = 65536;
      StateDirectory = "calagopus-wings";
      StateDirectoryMode = "0700";
      LogsDirectory = "calagopus-wings";
      RuntimeDirectory = "calagopus-wings";
      # Running containers have files from here mounted.
      RuntimeDirectoryPreserve = "yes";
    };
  };

  networking.firewall.allowedTCPPorts = [sftpPort];

  services.nginx.virtualHosts.${domain} = lib.nginx.mkProxy panelPort ''
    client_max_body_size 0;
    proxy_request_buffering off;
    proxy_read_timeout 86400;
    proxy_send_timeout 86400;
  '';
}
