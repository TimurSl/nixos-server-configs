# Панель на Glance: http://10.77.0.1:8300 (только через WireGuard).
#
# Ссылки на сайты берутся из services.nginx.virtualHosts: новый сервис с доменом
# появляется на панели сам. Данные Hydra, Patchouli и обновления входов собирает
# dashboard-data.py раз в 2 минуты и кладёт в JSON, который Glance читает через custom-api.
{
  config,
  lib,
  pkgs,
  ...
}: let
  glancePort = 8300;
  dataPort = 8399;
  wgIp = "10.77.0.1";
  stateDir = "/var/lib/dashboard-data";

  hydraPort = config.services.hydra.port;
  cachePort = 5050;

  data = file: "http://127.0.0.1:${toString dataPort}/${file}";

  dataConfig = pkgs.writeText "dashboard-data.json" (builtins.toJSON {
    inherit stateDir;
    hydra = {
      internalUrl = "http://127.0.0.1:${toString hydraPort}";
      publicUrl = config.services.hydra.hydraURL;
    };
    patchouli =
      lib.mapAttrsToList (name: inst: {
        inherit name;
        inherit (inst) inputs;
      })
      config.services.patchouli.instances;
    locks = [
      {
        name = "pussy";
        path = "/var/nixos-config/flake.lock";
      }
      {
        name = "pc";
        url = "https://codeberg.org/melvi/nixos-config/raw/branch/laptop/flake.lock";
      }
    ];
    # git ls-remote по ~60 репам не чаще раза в полчаса.
    upstreamTtl = 1800;
    cacheUrl = "http://${wgIp}:${toString cachePort}";
    cachePublicKey = "/var/lib/nix-cache-key/public";
  });

  # Все домены из nginx, кроме внутренних имён без точки (hermes-dashboard и т.п.).
  publicSites =
    map (name: {
      title = name;
      url = "https://${name}";
      # Сайт, который ответил 401/403/404, всё равно жив.
      alt-status-codes = [401 403 404];
    })
    (lib.filter (lib.hasInfix ".") (lib.attrNames config.services.nginx.virtualHosts));

  errorLine = ''
    {{ if .JSON.String "error" }}<p class="color-negative size-h6">{{ .JSON.String "error" }}</p>{{ end }}
  '';

  okClass = ''{{ if eq (.String "ok") "yes" }}color-positive{{ else }}color-negative{{ end }}'';

  customApi = title: file: cache: template: {
    type = "custom-api";
    inherit title cache;
    url = data file;
    template = errorLine + template;
  };
in {
  ### Сбор данных

  users.users.dashboard-data = lib.systemUser.mkSystemUser "dashboard-data" {homeMode = "755";};
  users.groups.dashboard-data = {};

  systemd.services.dashboard-data = {
    description = "Collect Hydra, Patchouli and flake update data for Glance";
    after = ["network-online.target" "hydra-server.service"];
    wants = ["network-online.target"];
    path = [pkgs.git pkgs.systemd];
    serviceConfig = {
      Type = "oneshot";
      User = "dashboard-data";
      Group = "dashboard-data";
      ExecStart = "${pkgs.python3}/bin/python3 ${./dashboard-data.py} ${dataConfig}";
      ProtectSystem = "strict";
      ReadWritePaths = [stateDir];
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };

  systemd.timers.dashboard-data = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "1m";
      OnUnitActiveSec = "2m";
    };
  };

  # JSON отдаётся только на localhost, наружу торчит одна панель.
  services.nginx.virtualHosts."dashboard-data" = {
    listen = [
      {
        addr = "127.0.0.1";
        port = dataPort;
      }
    ];
    root = "${stateDir}/public";
    locations."/".extraConfig = ''
      default_type application/json;
      add_header Cache-Control no-store;
    '';
  };

  ### Glance

  services.glance = {
    enable = true;
    settings = {
      server = {
        host = "0.0.0.0";
        port = glancePort;
      };

      theme = {
        background-color = "240 13 14";
        primary-color = "265 89 78";
        positive-color = "142 69 58";
        negative-color = "358 100 68";
        contrast-multiplier = 1.2;
      };

      pages = [
        {
          name = "pussy";
          width = "wide";
          columns = [
            {
              size = "small";
              widgets = [
                {
                  type = "server-stats";
                  servers = [
                    {
                      type = "local";
                      name = "pussy";
                    }
                  ];
                }
                {
                  type = "monitor";
                  title = "Внутреннее";
                  cache = "1m";
                  sites = [
                    {
                      title = "Hydra";
                      url = "http://${wgIp}:${toString hydraPort}";
                      check-url = "http://127.0.0.1:${toString hydraPort}";
                    }
                    {
                      title = "Binary cache";
                      url = "http://${wgIp}:${toString cachePort}/nix-cache-info";
                      check-url = "http://127.0.0.1:${toString cachePort}/nix-cache-info";
                    }
                  ];
                }
                {
                  type = "bookmarks";
                  groups = [
                    {
                      title = "Репы";
                      links = [
                        {
                          title = "nixos-server-configs";
                          url = "https://codeberg.org/melvi/nixos-server-configs";
                        }
                        {
                          title = "nixos-config (ПК)";
                          url = "https://codeberg.org/melvi/nixos-config";
                        }
                        {
                          title = "patchouli-deployment";
                          url = "https://codeberg.org/melvi/patchouli-deployment";
                        }
                      ];
                    }
                  ];
                }
              ];
            }

            {
              size = "full";
              widgets = [
                (customApi "Бинари и версии" "binaries.json" "1m" ''
                  <ul class="list list-gap-10 collapsible-container" data-collapse-after="12">
                  {{ range .JSON.Array "items" }}
                    <li>
                      <div class="flex justify-between items-center gap-10">
                        <a class="size-h4 color-highlight text-truncate" href="{{ .String "url" }}" target="_blank" rel="noreferrer">{{ .String "name" }}</a>
                        <span class="${okClass}">{{ .String "version" }}</span>
                      </div>
                      <div class="size-h6 color-subdue">{{ .String "job" }} · {{ .String "status" }} · {{ .String "when" }}{{ if .String "cached" }} · в кэше {{ .String "cached" }}{{ end }}</div>
                    </li>
                  {{ else }}
                    <li class="color-subdue">Hydra ещё ничего не собрала</li>
                  {{ end }}
                  </ul>
                '')

                {
                  type = "group";
                  widgets = [
                    (customApi "Очередь" "queue.json" "30s" ''
                      <ul class="list list-gap-10 collapsible-container" data-collapse-after="8">
                      {{ range .JSON.Array "items" }}
                        <li class="flex justify-between gap-10">
                          <a class="color-highlight text-truncate" href="{{ .String "url" }}" target="_blank" rel="noreferrer">{{ .String "job" }}</a>
                          <span class="color-subdue">{{ .String "when" }}</span>
                        </li>
                      {{ else }}
                        <li class="color-subdue">Очередь пуста</li>
                      {{ end }}
                      </ul>
                    '')
                    (customApi "CI (jobsets)" "jobsets.json" "1m" ''
                      <ul class="list list-gap-10">
                      {{ range .JSON.Array "items" }}
                        <li class="flex justify-between gap-10">
                          <a class="${okClass}" href="{{ .String "url" }}" target="_blank" rel="noreferrer">{{ .String "name" }}{{ if eq (.String "eval_error") "yes" }} · ошибка вычисления{{ end }}</a>
                          <span class="color-subdue">✓ {{ .String "succeeded" }} · ✗ {{ .String "failed" }} · ⏳ {{ .String "scheduled" }}</span>
                        </li>
                      {{ else }}
                        <li class="color-subdue">Добавь проекты в Hydra</li>
                      {{ end }}
                      </ul>
                    '')
                  ];
                }
              ];
            }

            {
              size = "small";
              widgets = [
                (customApi "Patchouli (CD)" "patchouli.json" "1m" ''
                  <ul class="list list-gap-10">
                  {{ range .JSON.Array "items" }}
                    <li>
                      <div class="flex justify-between"><span class="size-h4 ${okClass}">{{ .String "name" }}</span><span class="color-subdue">{{ .String "last" }}</span></div>
                      <div class="size-h6 color-subdue text-truncate">{{ .String "status" }} · {{ .String "inputs" }}</div>
                    </li>
                  {{ end }}
                  </ul>
                '')

                (customApi "Обновления входов" "updates.json" "5m" ''
                  <p class="color-highlight">{{ .JSON.String "summary" }}</p>
                  <ul class="list list-gap-10 collapsible-container" data-collapse-after="8">
                  {{ range .JSON.Array "items" }}
                    <li class="flex justify-between gap-10">
                      <span class="text-truncate {{ if eq (.String "state") "outdated" }}color-highlight{{ else }}color-subdue{{ end }}">{{ .String "flake" }}/{{ .String "input" }}</span>
                      <span class="size-h6 color-subdue">{{ .String "locked" }} {{ .String "detail" }}</span>
                    </li>
                  {{ end }}
                  </ul>
                '')

                {
                  type = "monitor";
                  title = "Сайты";
                  style = "compact";
                  cache = "5m";
                  sites = publicSites;
                }
              ];
            }
          ];
        }
      ];
    };
  };

  networking.firewall.extraInputRules = ''
    iifname "wg0" ip saddr 10.77.0.0/24 tcp dport ${toString glancePort} accept
  '';
}
