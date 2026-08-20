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
    cat = "bat";
    grep = "rg";
    find = "fd";
    df = "duf";
    du = "dust";
    top = "btop";
    dig = "doggo";
    traceroute = "mtr";
    psg = "sudo ps auxww | rg";
    pg = "pgrep -af";
    dfh = "duf";
    duh = "dust -d 1";
    dus = "dust -d 0";
    mem = "free -h";
    cd = "z";
    ls = "eza -la -T -L 1";
    lsd = "eza -la -T -L 2";
    dshp = "sudo -u deepseek-harness -H env DSH_HOME=/var/lib/deepseek-harness HOME=/var/lib/deepseek-harness dsh plugin --profile web add";
    koishi-auth = "sudo -u hartmanns-youkai-girl-bot -H bash -lc 'set -a; . /run/agenix/koishi-env; set +a; DATA_DIR=/var/lib/hartmanns-youkai-girl-bot TELEGRAM_SESSION_OUTPUT=/var/lib/hartmanns-youkai-girl-bot/telegram.session koishi-auth'";
    koishi-amnesia = "sudo -u hartmanns-youkai-girl-bot -H env DATA_DIR=/var/lib/hartmanns-youkai-girl-bot koishi-amnesia";
  };
}
