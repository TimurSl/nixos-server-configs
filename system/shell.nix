{pkgs, ...}: {
  programs.bash = {
    enable = true;
    completion.enable = true;

    interactiveShellInit = ''
      source ${pkgs.git}/share/bash-completion/completions/git
      eval "$(${pkgs.zoxide}/bin/zoxide init bash)"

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
