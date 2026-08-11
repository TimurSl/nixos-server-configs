{...}: {
  environment.shellAliases = {
    nrs = "nh os switch";
    ncfg = "cd /var/nixos-config/";
    nano = "micro";
    sc = "sudo systemctl";
    sst = "sudo systemctl status";
    sre = "sudo systemctl restart";
    slu = "systemctl list-units | rg";
    slogf = "journalctl -fu";
    gs = "git status";
    ga = "git add .";
    gc = "git commit -m";
    gp = "git push";
    gpl = "git pull";
    gl = "git log --oneline --graph --decorate | nl";
    lines = "cloc --exclude-dir=.git .";
    psg = "sudo ps auxww | rg";
    pg = "pgrep -af";
    dfh = "df -h";
    duh = "du -h --max-depth=1";
    dus = "du -sh";
    mem = "free -h";
    cd = "z";
    ls = "eza -la -T -L 1";
    lsd = "eza -la -T -L 2";
  };
}
