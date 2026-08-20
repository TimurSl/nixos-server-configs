{
  lib,
  pkgs,
  ...
}: let
  dshHome = "/var/lib/dsh";
  workspace = "/var/lib/dsh-workspace";
  runtimeDir = "/var/lib/dsh-runtime";
  dsh = "${runtimeDir}/node_modules/.bin/dsh";
  dshAuth = "${runtimeDir}/node_modules/.bin/dsh-auth";
  dshAuthNixosPatch = pkgs.dsh-auth-nixos-patch;
  dshVersion = "0.1.0-rc.7";
  dshAuthVersion = "0.2.3";
  authPort = 3081;
  dshPort = 3080;
  installRuntime = pkgs.writeShellScript "dsh-install-runtime" ''
    set -eu
    install -d -m 0755 -o root -g root ${runtimeDir}
    if [ ! -x ${dsh} ] || [ ! -x ${dshAuth} ]; then
      ${pkgs.nodejs_24}/bin/npm install \
        --prefix ${runtimeDir} \
        --no-audit \
        --no-fund \
        --omit=dev \
        @deepseek-ai/dsh@${dshVersion} \
        dsh-auth@${dshAuthVersion}
      chmod -R a+rX ${runtimeDir}
      chmod a+rx ${dsh} ${dshAuth}
    fi
    ${dshAuthNixosPatch}/bin/dsh-auth-nixos-patch ${runtimeDir}
  '';
  bootstrapAuth = pkgs.writeShellScript "dsh-auth-bootstrap" ''
    set -eu
    export PATH=${lib.makeBinPath [pkgs.nodejs_24 pkgs.pnpm pkgs.systemd]}:$PATH
    if [ ! -s /etc/dsh-auth/install-state.json ]; then
      ${dshAuth} setup \
        --non-interactive \
        --json \
        --dsh-service dsh-web.service \
        --dsh-home ${dshHome} \
        --dsh-executable ${dsh} \
        --profile web \
        --admin-bootstrap login-token \
        --login-token enabled \
        --mode http \
        --listen-address 127.0.0.1 \
        --http-port ${toString authPort} \
        --behind-tls-proxy \
        --upstream 127.0.0.1:${toString dshPort}
    fi
  '';
  dshCommand = pkgs.writeShellScriptBin "dsh" ''
    export PATH=${lib.makeBinPath [pkgs.nodejs_24 pkgs.systemd]}:$PATH
    exec ${dsh} "$@"
  '';
  dshAuthCommand = pkgs.writeShellScriptBin "dsh-auth" ''
    export PATH=${lib.makeBinPath [pkgs.nodejs_24 pkgs.systemd]}:$PATH
    exec ${dshAuth} "$@"
  '';
in {
  environment.systemPackages = [dshCommand dshAuthCommand];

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
      ExecStart = "${dsh} web --host 127.0.0.1 --port ${toString dshPort} --no-open --expose-internals";
      Restart = "on-failure";
      RestartSec = 5;
      NoNewPrivileges = true;
      PrivateTmp = true;
    };
  };

  systemd.services.dsh-auth-bootstrap = {
    description = "Initialize DeepSeek Harness authentication";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target" "dsh-web.service"];
    after = ["network-online.target" "dsh-web.service"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = bootstrapAuth;
      RemainAfterExit = true;
    };
  };

  services.nginx.virtualHosts."dsh.zenisoft.net.ua" = lib.nginx.mkProxy authPort "";
}
