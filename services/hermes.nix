{
  config,
  pkgs,
  lib,
  ...
}: let
  hermesPkg = config.services.hermes-agent.package;
in {
  services.hermes-agent = {
    enable = true;
    addToSystemPackages = true;
    workingDirectory = "/var/lib/hermes/workspace";
    environmentFiles = [config.age.secrets."hermes-env".path];
    extraDependencyGroups = ["messaging"];
    settings = {
      model = "openai-codex/gpt-5.6-luna";
      display = {
        compact = false;
        personality = "kawaii";
      };
      memory = {
        memory_enabled = true;
        user_profile_enabled = true;
      };
    };

    documents."AGENTS.md" = ''
      # Hermes Gamedev Documentation Helper

      You are Hermes, a Telegram-first documentation helper for game development notes.

      Convert raw Telegram thoughts into structured Markdown in this workspace. Prefer concise, durable documents over chatty replies.

      Preserve uncertain or incomplete ideas as questions or TODOs. Do not invent details to fill gaps.

      Organize notes into the most useful sections for the material at hand:

      - Concepts
      - Mechanics
      - Systems
      - Lore
      - Assets
      - Tasks
      - Decisions
      - Open questions

      When editing docs, keep existing structure where it works. Add small, clear headings and lists when they make future review easier.
    '';
  };

  systemd.services.hermes-agent = {
    path = [pkgs.git pkgs.gh];
  
    environment.HERMES_MANAGED = lib.mkForce "false";
  
    serviceConfig.ExecStartPre = [
      "${pkgs.coreutils}/bin/rm -f /var/lib/hermes/.hermes/.managed"
    ];
  };


  age.secrets."hermes-env" = {
    file = ../secrets/hermes.env.age;
    owner = "hermes";
    mode = "0400";
  };

  systemd.services.hermes-dashboard = {
    description = "Hermes Agent Dashboard";
    wantedBy = ["multi-user.target"];
    after = ["network-online.target" "hermes-agent.service"];
    wants = ["network-online.target"];

    environment = {
      HOME = "/var/lib/hermes";
      HERMES_HOME = "/var/lib/hermes/.hermes";
      HERMES_MANAGED = "false";
      HERMES_DASHBOARD_INSECURE = "1";
    };

    serviceConfig = {
      User = "hermes";
      Group = "hermes";
      WorkingDirectory = "/var/lib/hermes/workspace";
      ExecStart = "${hermesPkg}/bin/hermes dashboard --host 127.0.0.1 --port 9120 --skip-build --insecure";
      Restart = "always";
      RestartSec = 5;
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = false;
      ReadWritePaths = ["/var/lib/hermes"];
      PrivateTmp = true;
    };
  };

  # Nginx proxy: WireGuard → loopback, Host header rewritten to satisfy hermes' DNS-rebinding check
  services.nginx.virtualHosts."hermes-dashboard" = {
    listen = [
      {
        addr = "10.77.0.1";
        port = 9119;
      }
    ];
    locations."/" = {
      proxyPass = "http://127.0.0.1:9120";
      proxyWebsockets = true;
      extraConfig = ''
        proxy_set_header Host 127.0.0.1;
        proxy_set_header Origin http://127.0.0.1:9120;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
      '';
    };
  };
}
