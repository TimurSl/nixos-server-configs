{
  config,
  pkgs,
  ...
}: {
  environment.variables.EDITOR = "micro";

  age.secrets."latenrs-telegram-token" = {
    file = ../secrets/latenrs-telegram-token.age;
    owner = "root";
    mode = "0400";
  };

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
            
            logs() {
                journalctl -u "$1" -n 250 | lnav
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

            _latenrs_clean_output() {
              ${pkgs.perl}/bin/perl -pe 's/\e\][^\a]*(\a|\e\\)//g; s/\e\[[0-?]*[ -\/]*[@-~]//g; s/\[[0-?]*[ -\/]*[@-~]//g; s/\r/\n/g' \
                | ${pkgs.gnused}/bin/sed -E 's/[[:cntrl:]]//g; s/[[:space:]]+/ /g; s/^ //; s/ $//; /^[[:space:]]*$/d'
            }

            _latenrs_telegram_notify() {
              local status="$1"
              local log_file="$2"
              local token_file="${config.age.secrets."latenrs-telegram-token".path}"
              local token
              local outcome="failed"

              if [[ "$status" = 0 ]]; then
                outcome="succeeded"
              fi

              token="$(sudo ${pkgs.coreutils}/bin/cat "$token_file" 2>/dev/null || true)"
              if [[ -z "$token" ]]; then
                echo "latenrs telegram: token secret is empty or unreadable: $token_file"
                return 1
              fi

              local clean_tail
              clean_tail="$(${pkgs.coreutils}/bin/tail -n 80 "$log_file" 2>/dev/null \
                | _latenrs_clean_output \
                | ${pkgs.coreutils}/bin/tail -n 35)"

              local message
              message="latenrs: nh os switch $outcome (exit $status)
      host: $(${pkgs.nettools}/bin/hostname)
      log: $log_file

      last log lines:
      $clean_tail"

              local curl_config response_file http_code curl_status
              curl_config="$(${pkgs.coreutils}/bin/mktemp)" || return 1
              response_file="$(${pkgs.coreutils}/bin/mktemp)" || {
                ${pkgs.coreutils}/bin/rm -f "$curl_config"
                return 1
              }
              ${pkgs.coreutils}/bin/chmod 600 "$curl_config" "$response_file"
              printf 'url = "https://api.telegram.org/bot%s/sendMessage"\n' "$token" >"$curl_config"

              http_code="$(${pkgs.curl}/bin/curl --silent --show-error \
                --config "$curl_config" \
                --request POST \
                --data-urlencode "chat_id=999034568" \
                --data-urlencode "text=$message" \
                --output "$response_file" \
                --write-out '%{http_code}' 2>&1)"
              curl_status=$?
              ${pkgs.coreutils}/bin/rm -f "$curl_config"

              if [[ "$curl_status" -ne 0 || ! "$http_code" =~ ^2 ]]; then
                echo "latenrs telegram: send failed (curl=$curl_status, http=$http_code)"
                ${pkgs.coreutils}/bin/cat "$response_file" 2>/dev/null || true
                ${pkgs.coreutils}/bin/rm -f "$response_file"
                return 1
              fi

              ${pkgs.coreutils}/bin/rm -f "$response_file"
              echo "latenrs telegram: notification sent"
            }

            latenrs-notify-test() {
              local log_file
              log_file="$(${pkgs.coreutils}/bin/mktemp)" || return 1
              printf 'manual latenrs Telegram notification test\n' >"$log_file"
              _latenrs_telegram_notify 0 "$log_file"
              local status=$?
              ${pkgs.coreutils}/bin/rm -f "$log_file"
              return "$status"
            }

            latenrs() {
              sudo -v || return $?

              local log_dir="$HOME/.cache/latenrs"
              local log_file
              mkdir -p "$log_dir"
              log_file="$log_dir/$(date +%Y%m%d-%H%M%S).log"

              (
                while true; do
                  sudo -n -v || exit
                  sleep 15
                done
              ) &
              local sudo_keepalive_pid=$!

              (
                nh os switch --no-nom --log-format raw -d never 2>&1 | _latenrs_clean_output >"$log_file"
                local status=''${PIPESTATUS[0]}
                kill "$sudo_keepalive_pid" >/dev/null 2>&1 || true
                _latenrs_telegram_notify "$status" "$log_file" >>"$log_file" 2>&1 || true
                exit "$status"
              ) &

              local pid=$!
              disown "$pid"
              disown "$sudo_keepalive_pid"

              echo "started nh os switch in background"
              echo "pid: $pid"
              echo "log: $log_file"
              echo "watch: tail -f $log_file"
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
            complete -F _systemd_unit_completion sst sre slogf slu logs

            agenix() {
              case " $* " in
                *" -i "*|*" --identity "*)
                  command agenix "$@"
                  ;;
                *)
                  if [[ -r /etc/ssh/ssh_host_ed25519_key ]]; then
                    command agenix -i /etc/ssh/ssh_host_ed25519_key "$@"
                  else
                    command agenix "$@"
                  fi
                  ;;
              esac
            }
    '';
  };
}
