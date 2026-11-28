{
  config,
  lib,
  pkgs,
  ...
}: let
  domain = "git.zenisoft.net.ua";
  pagesDomain = "pages.zenisoft.net.ua";
  pagesOwners = ["melvi"];

  httpPort = 3030;
  sshPort = 2222;
  pagesPort = 3040;
  pagesMetricsPort = 3042;

  runnerName = "pussy";
  runnerIdPrefix = "7a656e69736f6674";
  runnerUuid = let
    hex = lib.concatMapStrings (c: lib.toLower (lib.toHexString (lib.strings.charToInt c))) (lib.stringToCharacters runnerIdPrefix);
  in "${lib.substring 0 8 hex}-${lib.substring 8 4 hex}-${lib.substring 12 4 hex}-${lib.substring 16 4 hex}-${lib.substring 20 12 hex}";
  runnerSecretDir = "/var/lib/forgejo-runner-secret";

  cfg = config.services.forgejo;
in {
  services.forgejo = {
    enable = true;
    package = pkgs.forgejo;
    database.type = "postgres";
    lfs.enable = true;
    settings = {
      DEFAULT.APP_NAME = "zenisoft git";
      server = {
        DOMAIN = domain;
        ROOT_URL = "https://${domain}/";
        HTTP_ADDR = "127.0.0.1";
        HTTP_PORT = httpPort;
        START_SSH_SERVER = true;
        SSH_DOMAIN = domain;
        SSH_PORT = sshPort;
        SSH_LISTEN_PORT = sshPort;
        BUILTIN_SSH_SERVER_USER = "git";
      };
      service.DISABLE_REGISTRATION = true;
      session.COOKIE_SECURE = true;
      repository.DEFAULT_PRIVATE = "private";
      actions.ENABLED = true;
    };
  };

  environment.systemPackages = [cfg.package];

  services.nginx.virtualHosts.${domain} = lib.recursiveUpdate (lib.nginx.mkProxy httpPort ''
    client_max_body_size 1g;
  '') {locations."/".recommendedProxySettings = false;};

  systemd.services.forgejo-runner-register = {
    description = "Register the local Forgejo Actions runner";
    after = ["forgejo.service"];
    requires = ["forgejo.service"];
    before = ["forgejo-runner-${runnerName}.service"];
    requiredBy = ["forgejo-runner-${runnerName}.service"];
    wantedBy = ["multi-user.target"];
    path = [cfg.package];
    environment = {
      USER = cfg.user;
      HOME = cfg.stateDir;
      FORGEJO_WORK_DIR = cfg.stateDir;
      FORGEJO_CUSTOM = cfg.customDir;
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = cfg.user;
      Group = cfg.group;
      StateDirectory = "forgejo-runner-secret";
      StateDirectoryMode = "0700";
    };
    script = ''
      if [ ! -s ${runnerSecretDir}/token ]; then
        umask 077
        printf '%s%s' ${runnerIdPrefix} "$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n')" > ${runnerSecretDir}/token
      fi
      forgejo forgejo-cli actions register --name ${runnerName} --secret-file ${runnerSecretDir}/token
    '';
  };

  services.forgejo-runner.instances.${runnerName} = {
    enable = true;
    settings = {
      runner = {
        capacity = 2;
        labels = [
          "ubuntu-latest:docker://node:22-bookworm"
          "docker:docker://node:22-bookworm"
        ];
      };
      cache.enabled = false;
      server.connections.default = {
        url = "https://${domain}/";
        uuid = runnerUuid;
      };
    };
    secrets.server.connections.default.token_url = "${runnerSecretDir}/token";
  };

  system.services.git-pages = {
    imports = [pkgs.git-pages.services.default];
    git-pages.settings = {
      server = {
        pages = "tcp/127.0.0.1:${toString pagesPort}";
        caddy = "-";
        metrics = "tcp/127.0.0.1:${toString pagesMetricsPort}";
      };
      wildcard = [
        {
          domain = pagesDomain;
          clone-url = "https://${domain}/<user>/<project>.git";
          index-repo = "pages";
          authorization = "forgejo";
        }
      ];
      limits = {
        max-site-size = "512M";
        allowed-repository-url-prefixes = ["https://${domain}/"];
        allowed-custom-headers = [
          "Cross-Origin-Opener-Policy"
          "Cross-Origin-Embedder-Policy"
          "Cross-Origin-Resource-Policy"
        ];
      };
    };
  };

  services.nginx.virtualHosts.${pagesDomain} = {
    serverName = "${lib.head pagesOwners}.${pagesDomain}";
    serverAliases = map (owner: "${owner}.${pagesDomain}") (lib.tail pagesOwners);
    forceSSL = true;
    enableACME = true;
    locations."/" =
      lib.nginx.mkLocationProxy pagesPort ''
        client_max_body_size 512m;
      ''
      // {recommendedProxySettings = false;};
  };

  networking.firewall.allowedTCPPorts = [sshPort];
}
