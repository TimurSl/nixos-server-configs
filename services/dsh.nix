{
  config,
  dsh-flakes,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.deepseek-harness;
  system = pkgs.stdenv.hostPlatform.system;

  dshPackage = dsh-flakes.packages.${system}.default.overrideAttrs (oldAttrs: {
    patches = (oldAttrs.patches or []) ++ [
      ../patches/dsh-10-77-local-privileged-hosts.patch
    ];
  });

  declarativeSkills = pkgs.runCommand "deepseek-harness-declarative-skills" { } ''
    set -eu
    mkdir -p "$out"
    add_skill() {
      marker="$1"
      skill_dir="$(dirname "$marker")"
      skill_name="$(basename "$skill_dir")"
      destination="$out/$skill_name"
      if [ -e "$destination" ] || [ -L "$destination" ]; then
        echo "duplicate declarative DSH skill name: $skill_name" >&2
        exit 1
      fi
      ln -s "$skill_dir" "$destination"
    }
    ${lib.concatMapStringsSep "\n" (root: ''
      for marker in $(find ${lib.escapeShellArg root} -type f -name SKILL.md | sort); do
        add_skill "$marker"
      done
    '') cfg.skills}
  '';

  # Derivation outputs are not present during Nix evaluation. Read and
  # validate package metadata in a build step, while also materializing the
  # immutable profile manifest and package links from the same result.
  pluginAssets = pkgs.runCommand "deepseek-harness-declarative-plugins" {
    nativeBuildInputs = [ pkgs.jq ];
  } ''
    set -eu
    mkdir -p "$out/node_modules"
    names="$TMPDIR/plugin-names.json"
    printf '%s\n' '[]' > "$names"

    add_plugin() {
      plugin="$1"
      manifest="$plugin/package.json"
      if [ ! -f "$manifest" ]; then
        echo "declarative DSH plugin is missing package.json: $plugin" >&2
        exit 1
      fi
      if ! jq -e '
        (.name | type == "string" and length > 0)
        and (.dsh | type == "object")
        and (.dsh.bundle | type == "object")
        and (.dsh.bundle.patch | type == "string")
      ' "$manifest" >/dev/null; then
        echo "declarative DSH plugin must contain a name and dsh.bundle.patch: $plugin" >&2
        exit 1
      fi
      name="$(jq -er '.name' "$manifest")"
      if [ -z "$name" ]; then
        echo "invalid declarative DSH plugin package name: $name" >&2
        exit 1
      fi
      case "$name" in
        @?*/*)
          package_name="$(printf '%s\n' "$name" | cut -d/ -f2-)"
          if [ -z "$package_name" ]; then
            echo "invalid declarative DSH plugin package name: $name" >&2
            exit 1
          fi
          case "$package_name" in
            .|..|*/*)
              echo "invalid declarative DSH plugin package name: $name" >&2
              exit 1
              ;;
          esac
          ;;
        .|..|*/*|/*)
          echo "invalid declarative DSH plugin package name: $name" >&2
          exit 1
          ;;
      esac
      link="$out/node_modules/$name"
      if [ -e "$link" ] || [ -L "$link" ]; then
        echo "duplicate declarative DSH plugin package name: $name" >&2
        exit 1
      fi
      mkdir -p "$(dirname "$link")"
      ln -s "$plugin" "$link"
      jq --arg name "$name" '. + [$name]' "$names" > "$names.next"
      mv "$names.next" "$names"
    }

    ${lib.concatMapStringsSep "\n" (plugin: "add_plugin ${lib.escapeShellArg (toString plugin)}") cfg.plugins}

    jq -n --slurpfile names "$names" '
      {
        name: "dsh-profile-web",
        private: true,
        dependencies: (reduce $names[0][] as $name ({}; .[$name] = "*")),
        dsh: { profile: { bundles: [
          "@deepseek-ai/dsh-base",
          "@deepseek-ai/dsh-web-app"
        ] + $names[0] } }
      }
    ' > "$out/package.json"
  '';

  profileDir = "${cfg.dataDir}/profiles/web";
  profileNodeModules = "${profileDir}/node_modules";
  declarativeProfileManifest = "${pluginAssets}/package.json";

  homePatch = pkgs.writeText "dsh-declarative-home-cordis.patch.yml" ''
    # Deployment-owned preferences. The profile itself remains runtime state;
    # this layer is immutable and is re-linked on every NixOS generation.
    - id: agent-presets
      config:
        default: ${cfg.defaultPreset}
  '';

  profileTmpfiles = [
    "d ${cfg.dataDir}/profiles 0750 ${cfg.user} ${cfg.group} - -"
    "d ${profileDir} 0750 ${cfg.user} ${cfg.group} - -"
    "L+ ${profileDir}/package.json - - - - ${declarativeProfileManifest}"
    "L+ ${profileNodeModules} - - - - ${pluginAssets}/node_modules"
    "L+ ${cfg.dataDir}/cordis.patch.yml - - - - ${homePatch}"
  ];

  trustedWireGuardAuthority = "10.77.0.1:3080";
in {
  options.services.deepseek-harness = {
    localTrustedHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ trustedWireGuardAuthority ];
      description = "Exact host[:port] authorities treated as local-equivalent by privileged APIs and the browser UI.";
    };

    plugins = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = ''
        DSH bundle/plugin packages managed by Nix. Each package must expose a
        package.json and a dsh.bundle declaration; it is linked read-only into
        the web profile and never installed by pnpm at runtime.
      '';
    };

    skills = lib.mkOption {
      type = lib.types.listOf lib.types.path;
      default = [ ];
      description = ''
        Immutable skill roots or skill repositories. Every discovered SKILL.md
        is exposed through the system skill root; user skills remain available
        from $DSH_HOME/skills and project roots.
      '';
    };

    defaultPreset = lib.mkOption {
      type = lib.types.strMatching "[a-zA-Z0-9][a-zA-Z0-9_-]*";
      default = "standard";
      description = "Default shipped agent preset. The standard preset is DSH's universal bash/filesystem/web/skills/subagent setup.";
    };

    sandbox.defaultMode = lib.mkOption {
      type = lib.types.enum [ "read-only" "workspace-write" "danger-full-access" ];
      default = "workspace-write";
      description = "Default per-agent filesystem policy. Workspace writes are confined to the assigned canonical workspace.";
    };
  };

  config = {
    # The standalone module owns the service user, /var/lib state, loopback
    # listener, ProtectSystem, and ReadWritePaths. This module supplies only
    # declarative assets and the deployment-specific trusted authority.
    services.deepseek-harness = {
      enable = true;
      package = dshPackage;
      host = "127.0.0.1";
      trustedHosts = [ trustedWireGuardAuthority ];
      extraEnvironment = {
        DSH_LOCAL_TRUSTED_HOSTS = lib.concatStringsSep "," cfg.localTrustedHosts;
        DSH_PERMISSION_MODE = cfg.sandbox.defaultMode;
        DSH_BUNDLED_SKILL_DIR = toString declarativeSkills;
        DSH_PLUGIN_MANAGEMENT = "declarative";
        WEB_SETTINGS_NAMESPACES = "*";
      };
    };

    systemd.tmpfiles.rules = profileTmpfiles;

    # No runtime npm/pnpm/git path is needed for loading store-resident
    # packages. The DSH package's own hermetic wrapper supplies Node and its
    # native sandbox launcher.

    systemd.services.nginx = {
      wants = [ "wireguard-wg0.service" ];
      after = [ "wireguard-wg0.service" ];
    };

    services.nginx.virtualHosts."10.77.0.1" = {
      listen = [
        {
          addr = "10.77.0.1";
          port = 3080;
        }
      ];
      locations."/" = {
        proxyPass = "http://127.0.0.1:3080";
        proxyWebsockets = true;
        recommendedProxySettings = false;
        extraConfig = ''
          # Only the one private authority is accepted at the proxy edge.
          # DSH itself receives this same authority as Host; forwarded headers
          # are deployment-generated, not client-controlled trust inputs.
          if ($http_host != "10.77.0.1:3080") { return 421; }
          proxy_set_header Host 10.77.0.1:3080;
          proxy_set_header X-Real-IP $remote_addr;
          proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          proxy_set_header X-Forwarded-Host 10.77.0.1:3080;
          proxy_set_header X-Forwarded-Proto $scheme;
          proxy_buffering off;
        '';
      };
    };
  };
}
