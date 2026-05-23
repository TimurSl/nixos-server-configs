{pkgs, ...}: {
  programs.bash = {
    enable = true;
    enableCompletion = true;

    interactiveShellInit = ''
      source ${pkgs.git}/share/bash-completion/completions/git
      eval "$(${pkgs.zoxide}/bin/xodide init bash)"
    '';
  };
}
