{
  lib,
  pkgs,
  config,
  ...
}: let
  dshHome = "/var/lib/dsh";
  workspace = "/var/lib/dsh-workspace";
  runtimeDir = "/var/lib/dsh-runtime";
  dsh = "${runtimeDir}/node_modules/.bin/dsh";
  dshVersion = "0.1.0-rc.7";
  dshPort = 3080;
  installRuntime = pkgs.writeShellScript "dsh-install-runtime" ''
    set -eu
    install -d -m 0755 -o root -g root ${runtimeDir}
    if [ ! -x ${dsh} ]; then
      ${pkgs.nodejs_24}/bin/npm install \
        --prefix ${runtimeDir} \
        --no-audit \
        --no-fund \
        --omit=dev \
        @deepseek-ai/dsh@${dshVersion}
      chmod -R a+rX ${runtimeDir}
      chmod a+rx ${dsh}
    fi
  '';
  dshCommand = pkgs.writeShellScriptBin "dsh" ''
    export PATH=${lib.makeBinPath [pkgs.nodejs_24 pkgs.systemd]}:$PATH
    exec ${dsh} "$@"
  '';
in {
  environment.systemPackages = [dshCommand];

  users.users.dsh = {
    isSystemUser = true;
    group = "dsh";
    home = dshHome;
    createHome = true;
  };
  users.groups.dsh = {};

  systemd.tmpfiles.rules = [
    "d ${dshHome} 0755 root dsh -"
    "d ${runtimeDir} 0755 root root -"
    "d ${workspace} 0750 dsh dsh -"
  ];

  systemd.services.dsh-runtime-install = {
    description = "Install pinned DeepSeek Harness runtime";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target"];
    before = ["dsh-web.service"];
    after = ["network-online.target"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = installRuntime;
      Environment = "PATH=${lib.makeBinPath [pkgs.nodejs_24 pkgs.pnpm]}:/run/current-system/sw/bin";
      RemainAfterExit = true;
    };
  };

  systemd.services.dsh-web = {
    description = "DeepSeek Harness Web";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target" "dsh-runtime-install.service"];
    after = ["network-online.target" "dsh-runtime-install.service"];
    path = [pkgs.nodejs_24 pkgs.pnpm pkgs.systemd];
    environment = {
      DSH_HOME = dshHome;
      HOME = workspace;
      NODE_ENV = "production";
    };
    serviceConfig = {
      Type = "simple";
      User = "dsh";
      Group = "dsh";
      WorkingDirectory = workspace;
      ExecStart = "${pkgs.nodejs_24}/bin/node --expose-internals ${dsh} web --host 127.0.0.1 --port ${toString dshPort} --trusted-host dsh.zenisoft.net.ua --no-open";
      Restart = "on-failure";
      RestartSec = 5;
      NoNewPrivileges = true;
      PrivateTmp = true;
    };
  };

  age.secrets."dsh-auth" = {
    file = ../secrets/dsh-auth.age;
    owner = "nginx";
    group = "nginx";
    mode = "0400";
  };

  services.nginx.virtualHosts."dsh.zenisoft.net.ua" = lib.recursiveUpdate (lib.nginx.mkProxy dshPort "") {
    basicAuthFile = config.age.secrets."dsh-auth".path;
  };
}
