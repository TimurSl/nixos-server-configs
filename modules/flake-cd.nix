# modules/flake-cd.nix
{ config, pkgs, lib, ... }:

with lib;

let cfg = config.services.flake-cd;
in {
  options.services.flake-cd = {
    enable = mkEnableOption "flake CD";

    flakePath = mkOption {
      type = types.str;
      example = "/etc/nixos";
    };

    inputs = mkOption {
      type = types.listOf types.str;
      default = [];
      example = [ "larp-fm" "cool-pug-bot" ];
      description = "inputs которые обновлять";
    };

    dates = mkOption {
      type = types.str;
      default = "*:*:00";
    };
  };

  config = mkIf cfg.enable {
    systemd.services.flake-cd = {
      description = "CD for ${concatStringsSep ", " cfg.inputs}";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        User = "root";
        WorkingDirectory = cfg.flakePath;
      };
      script = ''
        set -euo pipefail

        CHANGED=0

        ${concatMapStringsSep "\n" (input: ''
          OLD=$(${pkgs.nix}/bin/nix flake metadata ${cfg.flakePath} --json \
            | ${pkgs.jq}/bin/jq -r '.locks.nodes."${input}".locked.rev')

          ${pkgs.nix}/bin/nix flake update ${input} --flake ${cfg.flakePath}

          NEW=$(${pkgs.nix}/bin/nix flake metadata ${cfg.flakePath} --json \
            | ${pkgs.jq}/bin/jq -r '.locks.nodes."${input}".locked.rev')

          if [ "$OLD" != "$NEW" ]; then
            echo "${input}: $OLD -> $NEW"
            CHANGED=1
          else
            echo "${input}: no changes"
          fi
        '') cfg.inputs}

        if [ "$CHANGED" = "0" ]; then
          echo "nothing changed, skipping rebuild"
          ${pkgs.git}/bin/git checkout flake.lock
          exit 0
        fi

        ${pkgs.git}/bin/git add flake.lock
        ${pkgs.git}/bin/git commit -m "cd: updated inputs"
        ${pkgs.nixos-rebuild}/bin/nixos-rebuild switch --flake ${cfg.flakePath}
      '';
    };

    systemd.timers.flake-cd = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = cfg.dates;
        Persistent = true;
        RandomizedDelaySec = 0;
      };
    };
  };
}
