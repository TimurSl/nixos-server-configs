# modules/flake-cd.nix
{
  config,
  pkgs,
  lib,
  ...
}:
with lib; let
  cfg = config.services.flake-cd;
in {
  options.services.flake-cd = {
    enable = mkEnableOption "flake CD";
    flakePath = mkOption {
      type = types.str;
      example = "/etc/nixos";
      description = "путь до флейка";
    };
    inputs = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["larp-fm" "cool-pug-bot"];
      description = "inputs которые обновлять";
    };
    dates = mkOption {
      type = types.str;
      default = "*:*:00";
      description = "systemd OnCalendar выражение";
    };
    user = mkOption {
      type = types.str;
      description = "юзер владелец репо";
      example = "licking";
    };
    gitUserName = mkOption {
      type = types.str;
      default = "flake-cd";
      description = "имя автора коммитов";
    };
    gitUserEmail = mkOption {
      type = types.str;
      default = "flake-cd@localhost";
      description = "email автора коммитов";
    };
    randomizedDelaySec = mkOption {
      type = types.int;
      default = 0;
      description = "рандомизация запуска таймера в секундах";
    };
  };

  config = mkIf cfg.enable {
    security.sudo.extraRules = [
      {
        users = [cfg.user];
        commands = [
          {
            command = "${pkgs.nixos-rebuild}/bin/nixos-rebuild";
            options = ["NOPASSWD" "SETENV"];
          }
        ];
      }
    ];

    systemd.services.flake-cd = {
      description = "CD for ${concatStringsSep ", " cfg.inputs}";
      after = ["network-online.target"];
      wants = ["network-online.target"];

      serviceConfig = {
        Type = "oneshot";
        User = cfg.user;
        WorkingDirectory = cfg.flakePath;
        Environment = [
          "PATH=${pkgs.git}/bin:${pkgs.nix}/bin:${pkgs.jq}/bin:${pkgs.coreutils}/bin:${pkgs.systemd}/bin:/run/wrappers/bin:/run/current-system/sw/bin:/usr/bin:/bin"
          "GIT_AUTHOR_NAME=${cfg.gitUserName}"
          "GIT_AUTHOR_EMAIL=${cfg.gitUserEmail}"
          "GIT_COMMITTER_NAME=${cfg.gitUserName}"
          "GIT_COMMITTER_EMAIL=${cfg.gitUserEmail}"
        ];
      };

      script = ''
        set -euo pipefail

        log() { echo "[flake-cd] $*"; }

        if ! git rev-parse --git-dir >/dev/null 2>&1; then
          log "ERROR: ${cfg.flakePath} не git-репозиторий"
          exit 1
        fi

        OTHER_DIRTY=$(git status --porcelain | awk '{print $2}' | grep -v '^flake\.lock$' || true)

        if [ -n "$OTHER_DIRTY" ]; then
          log "в репо есть незакоммиченные изменения, пропускаю запуск:"
          echo "$OTHER_DIRTY" | while read -r f; do log "  $f"; done
          log "закоммить или откати их чтобы CD продолжил работать"
          exit 0
        fi

        if ! git diff --quiet flake.lock 2>/dev/null; then
          log "flake.lock грязный (остаток прошлого запуска), откатываю"
          git checkout flake.lock
        fi

        get_hash() {
          local input="$1"
          nix flake metadata ${cfg.flakePath} --json \
            | jq -r --arg name "$input" '
                .locks.nodes
                | to_entries[]
                | select(.key == $name or (.key | startswith($name + "_")))
                | .value.locked
                | (.narHash // .rev // .lastModified | tostring)
              ' \
            | head -n1
        }

        CHANGED=0
        UPDATED_INPUTS=""

        ${concatMapStringsSep "\n" (input: ''
            log "проверяю ${input}..."
            OLD=$(get_hash "${input}" || echo "")
            if [ -z "$OLD" ]; then
              log "WARNING: не найден input '${input}' в flake.lock, пропускаю"
            else
              if ! nix flake update ${input} --flake ${cfg.flakePath} 2>&1; then
                log "ERROR: nix flake update ${input} упал"
                exit 1
              fi
              NEW=$(get_hash "${input}" || echo "")
              if [ "$OLD" != "$NEW" ] && [ -n "$NEW" ]; then
                log "${input}: изменён ($OLD -> $NEW)"
                CHANGED=1
                UPDATED_INPUTS="$UPDATED_INPUTS ${input}"
              else
                log "${input}: без изменений"
              fi
            fi
          '')
          cfg.inputs}

        if [ "$CHANGED" = "0" ]; then
          if ! git diff --quiet flake.lock; then
            log "rev не менялись, но flake.lock отличается — откатываю lock"
            git checkout flake.lock
          fi
          log "ничего не изменилось, выхожу"
          exit 0
        fi

        if git diff --quiet flake.lock; then
          log "CHANGED=1 но flake.lock не изменён, что-то странное, выхожу"
          exit 0
        fi

        log "commiting flake.lock"
        git add flake.lock
        git commit -m "cd: updated inputs$UPDATED_INPUTS"

        log "starting nixos-rebuild switch"
        if ! sudo -n --preserve-env=PATH ${pkgs.nixos-rebuild}/bin/nixos-rebuild switch --flake ${cfg.flakePath}; then
          log "ERROR: nixos-rebuild exited with error"
          git reset --hard HEAD~1
          exit 1
        fi

        log "готово"
      '';
    };

    systemd.timers.flake-cd = {
      wantedBy = ["timers.target"];
      timerConfig = {
        OnCalendar = cfg.dates;
        Persistent = true;
        RandomizedDelaySec = cfg.randomizedDelaySec;
        Unit = "flake-cd.service";
      };
    };
  };
}
