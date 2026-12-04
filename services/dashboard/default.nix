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

  botPattern = "bot|lavis|hartmanns|satori|lasttg|hermes-agent";

  weatherLocation = "Kyiv, Ukraine";

  counters = [
    {
      text = "Прошло {days} {word} с первого коммита nixos-server-configs";
      since = "2026-03-30";
    }
    {
      text = "До апгрейда VPS {days} {word}";
      until = "2026-11-23";
    }
  ];

  payments = [
    {
      name = "Contabo VPS";
      amount = 32;
      currency = "EUR";
      every = "1m";
      from = "2026-10-22";
    }
  ];

  extraDomains = [];

  domainPrices = {};

  gitRepos = [
    "codeberg:melvi/nixos-server-configs"
    "codeberg:melvi/nixos-config@laptop"
    "codeberg:melvi/patchouli-deployment"
    "github:TimurSl/lavis-nix"
    "github:TimurSl/opendub"
  ];

  registrable = name: let
    parts = lib.splitString "." name;
    n = builtins.length parts;
    keep =
      if n >= 3 && builtins.elem (lib.concatStringsSep "." (lib.drop (n - 2) parts)) ["net.ua" "com.ua" "org.ua" "in.ua" "kiev.ua" "co.uk"]
      then 3
      else 2;
  in
    lib.concatStringsSep "." (lib.drop (n - keep) parts);

  domains = lib.unique (
    map registrable (lib.filter (lib.hasInfix ".") (lib.attrNames config.services.nginx.virtualHosts))
    ++ extraDomains
  );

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
    upstreamTtl = 1800;
    inherit counters domains domainPrices gitRepos;
    payments = map (p: p // lib.optionalAttrs (p.amount == 0) {amount = null;}) payments;
    domainTtl = 43200;
    payUrgentDays = 3;
    paySoonDays = 7;
    gitPerRepo = 5;
    gitTotal = 15;
    gitTtl = 600;
    cacheUrl = "http://${wgIp}:${toString cachePort}";
    cachePublicKey = "/var/lib/nix-cache-key/public";
  });

  systemConfig = pkgs.writeText "system-data.json" (builtins.toJSON {
    inherit stateDir botPattern;
    acmeCerts = lib.attrNames config.security.acme.certs;
    certWarnDays = 14;
    diskTtl = 1800;
    diskWarnGiB = 50;
    docker = config.virtualisation.docker.enable;
    mail = config.services.postfix.enable;
    fail2ban = config.services.fail2ban.enable;
    traffic = config.services.vnstat.enable;
    trafficInterface = "ens18";
    configRepo = "/var/nixos-config";
    generationsShown = 6;
  });

  publicSites =
    map (name: {
      title = name;
      url = "https://${name}";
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


  serverPage = {
    name = "Сервер";
    width = "wide";
    columns = [
      {
        size = "small";
        widgets = [
          {
            type = "clock";
            hour-format = "24h";
            timezones = [
              {
                timezone = "UTC";
                label = "UTC";
              }
            ];
          }
          (customApi "Счётчики" "counters.json" "1h" ''
            <ul class="list list-gap-8">
            {{ range .JSON.Array "items" }}
              <li class="size-h5 {{ if eq (.String "past") "yes" }}color-subdue{{ else }}color-highlight{{ end }}">{{ .String "text" }}</li>
            {{ end }}
            </ul>
          '')
          {
            type = "server-stats";
            servers = [
              {
                type = "local";
                name = "pussy";
              }
            ];
          }
          (customApi "Диск" "disk.json" "2m" ''
            <div class="flex justify-between items-center">
              <span class="size-h3 {{ if eq (.JSON.String "warn") "yes" }}color-negative{{ else }}color-highlight{{ end }}">{{ .JSON.String "free" }} свободно</span>
              <span class="color-subdue">занято {{ .JSON.String "usedPct" }}% из {{ .JSON.String "total" }}</span>
            </div>
            <ul class="list list-gap-8 margin-top-10">
            {{ range .JSON.Array "items" }}
              <li class="flex justify-between"><span>{{ .String "name" }}</span><span class="color-subdue">{{ .String "size" }} · {{ .String "pct" }}%</span></li>
            {{ end }}
            </ul>
            <p class="size-h6 color-subdue margin-top-5">размеры папок замерены {{ .JSON.String "measured" }} назад</p>
          '')
          (customApi "Трафик" "traffic.json" "10m" ''
            <div class="flex justify-between"><span>Сегодня</span><span class="color-subdue">↓ {{ .JSON.String "todayRx" }} · ↑ {{ .JSON.String "todayTx" }}</span></div>
            <div class="flex justify-between margin-top-5"><span>Этот месяц</span><span class="color-highlight">↓ {{ .JSON.String "monthRx" }} · ↑ {{ .JSON.String "monthTx" }}</span></div>
            <ul class="list list-gap-4 margin-top-10">
            {{ range .JSON.Array "items" }}
              <li class="flex justify-between size-h6 color-subdue"><span>{{ .String "name" }}</span><span>{{ .String "sum" }}</span></li>
            {{ end }}
            </ul>
            <p class="size-h6 color-subdue margin-top-5">{{ .JSON.String "iface" }}, всего {{ .JSON.String "total" }}</p>
          '')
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
                title = "Builder";
                url = "http://${wgIp}:3301";
                check-url = "http://127.0.0.1:3301";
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
          {
            type = "search";
            search-engine = "duckduckgo";
            placeholder = "Поиск… (!np пакеты, !no опции, !hm home-manager, !ng noogle)";
            bangs = [
              {
                title = "nixpkgs";
                shortcut = "!np";
                url = "https://search.nixos.org/packages?channel=unstable&query={QUERY}";
              }
              {
                title = "Опции NixOS";
                shortcut = "!no";
                url = "https://search.nixos.org/options?channel=unstable&query={QUERY}";
              }
              {
                title = "Home Manager";
                shortcut = "!hm";
                url = "https://home-manager-options.extranix.com/?query={QUERY}&release=master";
              }
              {
                title = "Noogle";
                shortcut = "!ng";
                url = "https://noogle.dev/q?term={QUERY}";
              }
              {
                title = "Codeberg";
                shortcut = "!cb";
                url = "https://codeberg.org/explore/repos?q={QUERY}";
              }
              {
                title = "GitHub";
                shortcut = "!gh";
                url = "https://github.com/search?q={QUERY}&type=repositories";
              }
            ];
          }

          (customApi "Упавшие сервисы" "failed.json" "1m" ''
            {{ if eq (len (.JSON.Array "items")) 0 }}
              <p class="color-positive">✓ Все юниты работают</p>
            {{ else }}
              <ul class="list list-gap-10">
              {{ range .JSON.Array "items" }}
                <li>
                  <div class="flex justify-between"><span class="size-h4 color-negative">{{ .String "name" }}</span><span class="color-subdue">{{ .String "since" }} назад</span></div>
                  <div class="size-h6 color-subdue text-truncate">{{ .String "log" }}</div>
                </li>
              {{ end }}
              </ul>
            {{ end }}
          '')

          (customApi "Генерации NixOS" "generations.json" "1m" ''
            <p class="size-h6 color-subdue">текущая #{{ .JSON.String "current" }}{{ if eq (.JSON.String "rebootNeeded") "yes" }} · <span class="color-negative">ядро обновилось, нужна перезагрузка</span>{{ end }}</p>
            <div class="margin-top-10">
            {{ range .JSON.Array "items" }}
              <div style="display:flex;gap:12px">
                <div style="display:flex;flex-direction:column;align-items:center;width:12px;flex-shrink:0">
                  <span style="width:12px;height:12px;border-radius:50%;margin-top:5px;box-sizing:border-box;{{ if eq (.String "current") "yes" }}background:var(--color-positive){{ else }}border:2px solid var(--color-text-subdue){{ end }}"></span>
                  <span style="flex:1;width:2px;min-height:12px;background:var(--color-separator)"></span>
                </div>
                <div style="flex:1;min-width:0;padding-bottom:12px">
                  <div class="flex justify-between gap-10">
                    <span class="size-h4 {{ if eq (.String "current") "yes" }}color-highlight{{ end }}">#{{ .String "n" }} <span class="color-primary">{{ .String "rev" }}</span>{{ if eq (.String "dirty") "yes" }}<span class="color-negative">-dirty</span>{{ end }}</span>
                    <span class="color-subdue">{{ .String "when" }} назад</span>
                  </div>
                  <div class="size-h6 text-truncate">{{ .String "msg" }}</div>
                  <div class="size-h6 color-subdue">nixpkgs {{ .String "nixpkgs" }} · {{ .String "version" }}{{ if eq (.String "booted") "yes" }} · загружена{{ end }}</div>
                </div>
              </div>
            {{ end }}
            </div>
          '')

          (customApi "Боты" "bots.json" "1m" ''
            <p class="color-subdue size-h6">{{ .JSON.String "summary" }}</p>
            <ul class="list list-gap-10 margin-top-5 collapsible-container" data-collapse-after="8">
            {{ range .JSON.Array "items" }}
              <li>
                <div class="flex justify-between gap-10">
                  <span class="size-h4 ${okClass}">{{ .String "name" }}</span>
                  <span class="color-subdue">{{ if eq (.String "ok") "yes" }}{{ .String "uptime" }}{{ else }}{{ .String "state" }}{{ end }}{{ if ne (.String "restarts") "0" }} · ↻{{ .String "restarts" }}{{ end }}</span>
                </div>
                <div class="size-h6 color-subdue text-truncate">{{ .String "log" }}</div>
              </li>
            {{ end }}
            </ul>
          '')

          (customApi "Бинари и версии" "binaries.json" "1m" ''
            <ul class="list list-gap-10 collapsible-container" data-collapse-after="8">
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
              (customApi "Коммиты" "commits.json" "5m" ''
                <ul class="list list-gap-10 collapsible-container" data-collapse-after="8">
                {{ range .JSON.Array "items" }}
                  <li>
                    <div class="flex justify-between gap-10">
                      <span class="text-truncate"><a class="color-primary" href="{{ .String "url" }}" target="_blank" rel="noreferrer">{{ .String "sha" }}</a> {{ .String "msg" }}</span>
                      <span class="color-subdue">{{ .String "when" }}</span>
                    </div>
                    <div class="size-h6 color-subdue">{{ .String "host" }}:{{ .String "repo" }} · {{ .String "author" }}</div>
                  </li>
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
          (customApi "Оплаты" "payments.json" "1h" ''
            <ul class="list list-gap-10">
            {{ range .JSON.Array "items" }}
              <li>
                <div class="flex justify-between gap-10">
                  <span class="size-h4 text-truncate">{{ .String "name" }}</span>
                  <span class="{{ if eq (.String "state") "ok" }}color-subdue{{ else if eq (.String "state") "soon" }}color-highlight{{ else }}color-negative{{ end }}">{{ if eq (.String "state") "unknown" }}дата неизвестна{{ else }}{{ .String "when" }}{{ end }}</span>
                </div>
                <div class="size-h6 color-subdue">{{ .String "kind" }} · {{ .String "due" }}{{ if .String "amount" }} · {{ .String "amount" }}{{ end }}</div>
              </li>
            {{ end }}
            </ul>
            {{ if .JSON.String "summary" }}<p class="size-h6 color-subdue margin-top-10">{{ .JSON.String "summary" }}</p>{{ end }}
          '')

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

          (customApi "Сертификаты" "certs.json" "10m" ''
            <p class="color-subdue size-h6">{{ .JSON.String "summary" }}</p>
            <ul class="list list-gap-8 margin-top-5 collapsible-container" data-collapse-after="5">
            {{ range .JSON.Array "items" }}
              <li class="flex justify-between gap-10">
                <span class="text-truncate">{{ .String "name" }}</span>
                <span class="{{ if eq (.String "state") "ok" }}color-subdue{{ else }}color-negative{{ end }}">{{ .String "days" }} дн</span>
              </li>
            {{ end }}
            </ul>
          '')

          (customApi "Почта и fail2ban" "security.json" "2m" ''
            {{ if .JSON.String "mailQueue" }}
              <div class="flex justify-between">
                <span>Очередь почты</span>
                <span class="{{ if eq (.JSON.String "mailOk") "yes" }}color-subdue{{ else }}color-negative{{ end }}">{{ .JSON.String "mailQueue" }} (отложено {{ .JSON.String "mailDeferred" }})</span>
              </div>
            {{ end }}
            <ul class="list list-gap-8 margin-top-10">
            {{ range .JSON.Array "items" }}
              <li class="flex justify-between"><span>{{ .String "jail" }}</span><span class="color-subdue">в бане {{ .String "banned" }} · всего {{ .String "total" }}</span></li>
            {{ end }}
            </ul>
          '')

          (customApi "Docker" "docker.json" "1m" ''
            <ul class="list list-gap-10">
            {{ range .JSON.Array "items" }}
              <li>
                <div class="flex justify-between gap-10"><span class="${okClass}">{{ .String "name" }}</span><span class="color-subdue size-h6">{{ .String "status" }}</span></div>
                <div class="size-h6 color-subdue text-truncate">{{ .String "image" }}</div>
              </li>
            {{ else }}
              <li class="color-subdue">Контейнеров нет</li>
            {{ end }}
            </ul>
          '')

          (customApi "Обновления входов" "updates.json" "5m" ''
            <p class="color-highlight">{{ .JSON.String "summary" }}</p>
            <ul class="list list-gap-10 collapsible-container" data-collapse-after="6">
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
  };


  feedPage = {
    name = "Лента";
    width = "wide";
    columns = [
      {
        size = "full";
        widgets = [
          {
            type = "group";
            widgets = [
              {
                type = "reddit";
                subreddit = "NixOS";
                show-thumbnails = true;
                collapse-after = 10;
              }
              {
                type = "rss";
                title = "NixOS Discourse";
                limit = 20;
                collapse-after = 10;
                feeds = [
                  {
                    url = "https://discourse.nixos.org/latest.rss";
                    title = "Discourse";
                  }
                ];
              }
              {
                type = "hacker-news";
                collapse-after = 10;
              }
              {
                type = "lobsters";
                collapse-after = 10;
              }
            ];
          }
        ];
      }
      {
        size = "small";
        widgets = [
          {
            type = "calendar";
            first-day-of-week = "monday";
          }
          {
            type = "weather";
            location = weatherLocation;
            units = "metric";
            hour-format = "24h";
          }
          {
            type = "releases";
            show-source-icon = true;
            collapse-after = 6;
            repositories = [
              {
                repository = "teamspeak/teamspeak6-server";
                include-prereleases = true;
              }
              "hyprwm/Hyprland"
              "hase9awa/hyprstack-shell"
              "Supreeeme/xrizer"
              "WiVRn/WiVRn"
              "AyuGram/AyuGramDesktop"
              "glanceapp/glance"
            ];
          }
        ];
      }
    ];
  };
in {

  users.users.dashboard-data = lib.systemUser.mkSystemUser "dashboard-data" {homeMode = "755";};
  users.groups.dashboard-data = {};

  systemd.services.dashboard-data = {
    description = "Collect Hydra, Patchouli and flake update data for Glance";
    after = ["network-online.target" "hydra-server.service"];
    wants = ["network-online.target"];
    path = [pkgs.git pkgs.systemd pkgs.whois];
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


  systemd.services.dashboard-system-data = {
    description = "Collect failed units, bots, disk, certs, docker, mail and fail2ban data for Glance";
    path =
      [pkgs.systemd pkgs.coreutils pkgs.openssl pkgs.git]
      ++ lib.optional config.services.vnstat.enable pkgs.vnstat
      ++ lib.optional config.virtualisation.docker.enable config.virtualisation.docker.package
      ++ lib.optional config.services.postfix.enable config.services.postfix.package
      ++ lib.optional config.services.fail2ban.enable config.services.fail2ban.package;
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.python3}/bin/python3 ${./system-data.py} ${systemConfig}";
      Nice = 19;
      IOSchedulingClass = "idle";
      PrivateTmp = true;
      ProtectHome = "read-only";
    };
  };

  systemd.timers.dashboard-system-data = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "2m";
      OnUnitActiveSec = "2m";
    };
  };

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


  services.vnstat.enable = true;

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

      pages = [serverPage feedPage];
    };
  };

  networking.firewall.extraInputRules = ''
    iifname "wg0" ip saddr 10.77.0.0/24 tcp dport ${toString glancePort} accept
  '';
}
