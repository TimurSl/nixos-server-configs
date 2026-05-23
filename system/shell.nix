{...}:
{
	 programs.bash = {
    enable = true;
    enableCompletion = true;

    initExtra = ''
      source ${pkgs.git}/share/bash-completion/completions/git
      eval "$(${pkgs.xodide}/bin/xodide init bash)"
    '';
	};
}
