{pkgs, ...}: {
  programs.bash = {
    enable = true;
    completion.enable = true;

    interactiveShellInit = ''
      source ${pkgs.git}/share/bash-completion/completions/git
      eval "$(${pkgs.zoxide}/bin/zoxide init bash)"
    '';
  };
}
