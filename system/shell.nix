{pkgs, ...}: {
  programs.bash = {
    enable = true;
    completion.enable = true;

    interactiveShellInit = ''
      source ${pkgs.git}/share/bash-completion/completions/git
      eval "$(${pkgs.zoxide}/bin/zoxide init bash)"

      ports() {
        sudo ss -H -ltnu | ${pkgs.gawk}/bin/awk '{local = $5; sub(/^.*:/, "", local); if (local ~ /^[0-9]+$/) print local}' | sort -nu
      }

      listen() {
        sudo ss -H -ltn | ${pkgs.gawk}/bin/awk '{local = $5; sub(/^.*:/, "", local); if (local ~ /^[0-9]+$/) print local}' | sort -nu
      }

      ipo() {
        if [[ -z "$1" ]]; then
          echo "usage: ipo <port>"
          return 2
        fi

        local port="$1"
        local matches
        matches="$(sudo ss -H -ltnup | ${pkgs.gawk}/bin/awk -v port="$port" '{local = $5; sub(/^.*:/, "", local); if (local == port) print}')"

        if [[ -z "$matches" ]]; then
          echo "closed"
          return 1
        fi

        printf '%s\n' "$matches" | ${pkgs.gawk}/bin/awk '
          {
            proto = $1
            addr = $5
            process = $0
            if (process ~ /users:\(\(/) {
              sub(/^.*users:\(\(/, "", process)
              sub(/\)\).*$/, "", process)
              print proto " " addr " " process
            } else {
              print proto " " addr " open but empty"
            }
          }
        '
      }

      _systemd_unit_completion() {
        local cur
        cur="''${COMP_WORDS[COMP_CWORD]}"
        COMPREPLY=(
          $(compgen -W "$(systemctl list-units --all --plain --no-legend | ${pkgs.gawk}/bin/awk '{print $1}')" -- "$cur")
        )
      }

      # Bash does not automatically reuse command completions for aliases.
      # Keep the common systemd aliases convenient anyway.
      complete -F _systemd_unit_completion sst sre slogf slu
    '';
  };
}
