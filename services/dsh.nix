{
  config,
  dsh-flakes,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.deepseek-harness;
  system = pkgs.stdenv.hostPlatform.system;

  dshPackage = dsh-flakes.packages.${system}.default.overrideAttrs (oldAttrs: {
    patches =
      (oldAttrs.patches or [])
      ++ [
        ../patches/dsh-10-77-local-privileged-hosts.patch
        ../patches/dsh-nix-runtime-plugin.patch
      ];
  });

  dshRuntimeNodeModules = "${dshPackage}/libexec/dsh/node_modules";

  dshFilesSource = pkgs.fetchFromGitHub {
    owner = "taxueseek";
    repo = "dsh-files";
    rev = "a5d8d3452b6b9f00396ba976ca416d6f07acf78c";
    hash = "sha256-DzkO1MQ1RJKo0kjyGmoxqLusJA+tIFisBrfYlKmq8gA=";
  };

  dshGithubSource = pkgs.fetchFromGitHub {
    owner = "PerryLink";
    repo = "dsh-github";
    rev = "3e8b094f50d57339b0854aa0cafa0627d9ab4d84";
    hash = "sha256-DHh/d9HjbPnJRHP0HbprRsS/CXs6gZpovGaeDS6lCwM=";
  };

  dshLlmVerifierSource = pkgs.fetchFromGitHub {
    owner = "Web0926";
    repo = "dsh-llm-verifier";
    rev = "ce06d928d495b865920aa0b24907a3b8d3ead669";
    hash = "sha256-n1Ir/JeuihHXMErvGSMrdVrFK3nqTJN8QItJO3qXRRQ=";
  };

  dshScienceSource = pkgs.fetchFromGitHub {
    owner = "biociao";
    repo = "dsh-science";
    rev = "23767ab2f8d7bcf84a0820daa4c6ae79549da000";
    hash = "sha256-wfJr6UyVukDaEwambfwDrtuvEf2WS1PJYKSDEkSkTH4=";
  };

  dshSubscriptionsSource = pkgs.fetchFromGitHub {
    owner = "V1ki";
    repo = "dsh-plugin-subscriptions";
    rev = "30c08a8a2b13683403e760a93dbe1d6f861e6a41";
    hash = "sha256-OPTiSUJYNsvmVp8ijC4ARVbS11odrIhQ+IfCKl45WVI=";
  };

  # The subscriptions repository publishes its TypeScript sources but not
  # lib/. Build the self-contained release entry with the same DSH runtime
  # that will resolve its peer imports at service runtime.
  dshSubscriptions = pkgs.stdenv.mkDerivation {
    pname = "dsh-plugin-subscriptions";
    version = "0.5.0";
    src = dshSubscriptionsSource;

    nativeBuildInputs = [pkgs.nodejs_22];

    buildPhase = ''
      set -eu
      mkdir -p node_modules/@types
      ln -s ${dshRuntimeNodeModules}/@deepseek-ai node_modules/@deepseek-ai
      ln -s ${dshRuntimeNodeModules}/@types/node node_modules/@types/node
      ln -s ${dshRuntimeNodeModules}/.pnpm/node_modules/@types/react node_modules/@types/react
      ln -s ${dshRuntimeNodeModules}/.pnpm/node_modules/react node_modules/react
      ln -s ${dshRuntimeNodeModules}/.pnpm/node_modules/react-dom node_modules/react-dom
      ln -s ${dshRuntimeNodeModules}/typescript node_modules/typescript
      ln -s ${dshRuntimeNodeModules}/tsdown node_modules/tsdown
      node node_modules/tsdown/dist/run.mjs -c tsdown.prepare.config.ts
    '';

    installPhase = ''
      mkdir -p "$out"
      cp -a lib package.json cordis.patch.yml "$out/"
    '';
  };

  dshGithub = pkgs.stdenv.mkDerivation {
    pname = "dsh-github";
    version = "0.6.4";
    src = dshGithubSource;

    nativeBuildInputs = [
      pkgs.nodejs_22
    ];

    buildPhase = ''
      set -eu

      mkdir -p node_modules/@types

      # Build against the exact DSH runtime used by the service.
      ln -s ${dshRuntimeNodeModules}/@deepseek-ai node_modules/@deepseek-ai
      ln -s ${dshRuntimeNodeModules}/@types/node node_modules/@types/node
      ln -s ${dshRuntimeNodeModules}/typescript node_modules/typescript

      node node_modules/typescript/bin/tsc --noEmitOnError
      node scripts/fix-dts.mjs

      test -f lib/index.js
    '';

    installPhase = ''
      set -eu
      mkdir -p "$out"

      cp -a \
        lib \
        package.json \
        cordis.patch.yml \
        action.yml \
        scripts \
        README*.md \
        LICENSE \
        "$out/"
    '';
  };

  # dsh-files is published with parser dependencies rather than bundling
  # them. Keep those dependencies in the immutable package because the
  # declarative profile deliberately has no runtime pnpm installation step.
  dshFiles = pkgs.stdenv.mkDerivation {
    pname = "dsh-files";
    version = "0.2.0";
    src = dshFilesSource;

    pnpmDeps = pkgs.fetchPnpmDeps {
      pname = "dsh-files";
      version = "0.2.0";
      src = dshFilesSource;
      fetcherVersion = 3;
      pnpm = pkgs.pnpm_10;
      hash = "sha256-SOuRUXsh7gtXGQmU1ONEFpm6T/JVTVvbYVHlHkqM/oQ=";
    };

    nativeBuildInputs = [
      pkgs.nodejs_22
      pkgs.pnpm_10
      pkgs.pnpmConfigHook
    ];

    buildPhase = ''
      pnpm prune --prod
      # These are DSH peers. Resolve them from the immutable DSH runtime so
      # the plugin does not create a second Cordis/React runtime.
      rm -rf node_modules/@deepseek-ai node_modules/react
      ln -s ${dshRuntimeNodeModules}/@deepseek-ai node_modules/@deepseek-ai
      ln -s ${dshRuntimeNodeModules}/.pnpm/node_modules/react node_modules/react
    '';

    installPhase = ''
      mkdir -p "$out"
      cp -a lib package.json cordis.patch.yml node_modules "$out/"
    '';
  };

  # dsh-science carries dsh-model-tier as a workspace companion package, but
  # its bundle patch resolves that package from the profile root.
  dshModelTier = pkgs.runCommand "dsh-model-tier" {} ''
    mkdir -p "$out"
    cp -a ${dshScienceSource}/packages/dsh-model-tier/. "$out/"
  '';

  dshLlmVerifier = pkgs.stdenv.mkDerivation {
    pname = "dsh-llm-verifier";
    version = "0.1.0";
    src = dshLlmVerifierSource;

    nativeBuildInputs = [
      pkgs.nodejs_22
    ];

    buildPhase = ''
      set -eu

      mkdir -p node_modules/@types

      # Compile against exactly the same DSH packages that will be available
      # when the plugin is loaded at runtime.
      ln -s ${dshRuntimeNodeModules}/@deepseek-ai node_modules/@deepseek-ai
      ln -s ${dshRuntimeNodeModules}/@types/node node_modules/@types/node
      ln -s ${dshRuntimeNodeModules}/typescript node_modules/typescript

      node node_modules/typescript/bin/tsc \
        -p tsconfig.build.json

      test -f lib/index.js
    '';

    installPhase = ''
      set -eu
      mkdir -p "$out"

      cp -a \
        lib \
        python \
        package.json \
        cordis.patch.yml \
        README.md \
        "$out/"
    '';
  };

  # Pinned bundle sources. The first entry is the repository behind the
  # skillsllm.com/skill/dsh-plugin-subscriptions listing.
  dshPlugins = [
    dshSubscriptions
    (pkgs.fetchFromGitHub {
      owner = "a735624258";
      repo = "dsh-skill-picker";
      rev = "aff4f33ea69f59588dec7fc5847c734452a27b2d";
      hash = "sha256-pwUDtR2CgJH4jAoPVLN3hUKTLs6fhkHmj+TWcxFuVak=";
    })
    (pkgs.fetchFromGitHub {
      owner = "BruceLanLan";
      repo = "dsh-tier-router";
      rev = "f8da55b4c599c4c6d3c254aca2bb2cf9c81d37a7";
      hash = "sha256-+B97ub4HyeuDme1MfslG2I4VakvWE8N9TY27DJAfr+0=";
    })
    (pkgs.fetchFromGitHub {
      owner = "PerryLink";
      repo = "dsh-plugin-guide";
      rev = "ec4411abb64836164dca44cca66a7b44a149f982";
      hash = "sha256-PB4VZZkgYtG+a8iy/ITefvUsy7vANsFczAwu93/6MGA=";
    })
    (pkgs.fetchFromGitHub {
      owner = "AKS1st";
      repo = "dsh-skill-manager";
      rev = "e5bdac91e6a69545ecccd6b2b1cf284e87cb441a";
      hash = "sha256-daUAPD6EGI2UO9sRFQCIzBwkAtBYwmQV4fyRuhq4IH8=";
    })
    (pkgs.fetchFromGitHub {
      owner = "GanyuanRan";
      repo = "Aegis";
      rev = "fea84dd545385ebdbe1c7ceab0d2afb8fe9d4600";
      hash = "sha256-gJ7PLfeOwthwtK6EfE+cRXX20uQKQi77G7LK2KCI3A0=";
    })
    (pkgs.fetchFromGitHub {
      owner = "940842546";
      repo = "dsh-permissions";
      rev = "c9e5e7394df2a30e7c292980729935a3482c7ce8";
      hash = "sha256-SmEkk87mxF8WKjHq+s+HfZWl76XPmSlHTMjbxehet2A=";
    })
    dshScienceSource
    dshModelTier
    (pkgs.fetchFromGitHub {
      owner = "EvilIrving";
      repo = "dsh-proof";
      rev = "7e5fb648ac9361e6705b4e139dda9da8fdb5eaac";
      hash = "sha256-tdOo1HODYiw4tx9I8hEYvgPju3L32f/J6c9LCUTb0ic=";
    })
    (pkgs.fetchFromGitHub {
      owner = "2006spy";
      repo = "dsh-token-billing";
      rev = "91ccbce56de941e9de186db72ed48152bf81a802";
      hash = "sha256-99OAXgd5R6gWF9YChzQcF+AEmvmsOZ/mGyq6RSoIH6I=";
    })
    dshFiles
    (pkgs.fetchFromGitHub {
      owner = "minybear";
      repo = "DeepSeek-Harness-Pet";
      rev = "ed48a0bf74bef5ed9b575d4c796495f5aaf6777b";
      hash = "sha256-3NWEYX4qiGck0/GlX7n0mjC7+H+7HrGv2Ksr8bNAG68=";
    })
    (pkgs.fetchFromGitHub {
      owner = "TimurSl";
      repo = "dsh-workspace-sync";
      rev = "5d4861bb982b006815aecb21f7524d6201fce29d";
      hash = "sha256-uqBTipiTXLsla13SQR1T9t+sTlS6xiDz8ftP0PVn5+c=";
    })
    (pkgs.fetchFromGitHub {
      owner = "TimurSl";
      repo = "dsh-plugin-git-full";
      rev = "8b26107febd90bc8dffa4830e8c12f3f3ede6d7e";
      hash = "sha256-yaISo75keXB+UFCqkqhAqroYsB1oUbbKYJ2Q6xtqsT8=";
    })
    dshLlmVerifier
    (pkgs.fetchFromGitHub {
      owner = "LiZhenNet";
      repo = "dsh-antigravity";
      rev = "94957767c5e247d86cec8833fb1b67f659078af6";
      hash = "sha256-Y7KCH4d4g7Ul+SRahLOLqv0RyUpyMlZ1SRqeu0XhdRg=";
    })
    dshGithub
    (pkgs.fetchFromGitHub {
      owner = "lehhair";
      repo = "dsh-diff-viewer";
      rev = "d576c00cc7db52695d69f86142d4454380fed236";
      hash = "sha256-1OHb9NSFcYWh1d8froFraT7HwAeyU4+i+ru945y2jE8=";
    })
    (pkgs.fetchFromGitHub {
      owner = "omdsh-dev";
      repo = "DSH-better-sidebar";
      rev = "3b1898f9cb74edf4ca542ff84430eaf346dd05f4";
      hash = "sha256-FyZnSuZCgnMcCs1k7iaTddYBQ3pY+JdoNHdZWksvg8M=";
    })
  ];

  declarativeSkills = pkgs.runCommand "deepseek-harness-declarative-skills" {} ''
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
      '')
      cfg.skills}
  '';

  # Derivation outputs are not present during Nix evaluation. Read and
  # validate package metadata in a build step. Each package gets a private
  # immutable payload with links to the matching DSH runtime peers. The public
  # node_modules entries remain symlinks, so the profile can materialize them
  # without making the package contents writable or losing Node's package
  # local resolution root.
  pluginAssets =
    pkgs.runCommand "deepseek-harness-declarative-plugins" {
      nativeBuildInputs = [pkgs.jq];
    } ''
      set -eu
      mkdir -p "$out/node_modules" "$out/payloads"
      names="$TMPDIR/plugin-names.json"
      plugin_roots="$TMPDIR/plugin-roots.tsv"
      printf '%s\n' '[]' > "$names"
      : > "$plugin_roots"

      runtime_modules=${lib.escapeShellArg (toString dshRuntimeNodeModules)}
      prebuilt_dsh_files=${lib.escapeShellArg (toString dshFiles)}

      add_runtime_dependency() {
        package_root="$1"
        dependency="$2"
        link="$package_root/node_modules/$dependency"
        if [ -e "$link" ] || [ -L "$link" ]; then
          return 0
        fi

        # A dependency supplied by another declarative plugin is linked through
        # the profile package map. All plugin roots have been registered before
        # this second pass runs, so forward references are safe.
        profile_link="$out/node_modules/$dependency"
        if [ -e "$profile_link" ] || [ -L "$profile_link" ]; then
          mkdir -p "$(dirname "$link")"
          ln -s "$profile_link" "$link"
          return 0
        fi

        for candidate in "$runtime_modules/$dependency" "$runtime_modules/.pnpm/node_modules/$dependency"; do
          if [ -e "$candidate" ] || [ -L "$candidate" ]; then
            mkdir -p "$(dirname "$link")"
            ln -s "$candidate" "$link"
            return 0
          fi
        done

        # Keep the package self-contained when it ships its own dependency tree;
        # only peer/runtime packages supplied by DSH need the fallback links.
        echo "warning: DSH dependency is not in the DSH runtime or plugin map: $dependency (for $package_root)" >&2
      }

      add_runtime_alias() {
        package_root="$1"
        dependency="$2"
        candidate="$3"
        link="$package_root/node_modules/$dependency"
        if [ -e "$link" ] || [ -L "$link" ]; then
          return 0
        fi
        if [ ! -e "$candidate" ] && [ ! -L "$candidate" ]; then
          echo "warning: DSH compatibility alias target is missing: $candidate (for $package_root)" >&2
          return 0
        fi
        mkdir -p "$(dirname "$link")"
        ln -s "$candidate" "$link"
      }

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

        payload="$out/payloads/$name"
        mkdir -p "$(dirname "$payload")"
        if [ "$plugin" = "$prebuilt_dsh_files" ]; then
          # dsh-files already contains its production parser dependency tree;
          # keep that large immutable derivation shared instead of copying it.
          payload="$plugin"
        else
          cp -a --no-preserve=mode,ownership "$plugin" "$payload"
        fi

        entrypoint="$(
          jq -r '
            if ((.exports // {})["."] | type) == "string" then
              .exports["."]
            elif (((.exports // {})["."] // {}).default | type) == "string" then
              .exports["."].default
            elif (.module | type) == "string" then
              .module
            elif (.main | type) == "string" then
              .main
            else
              empty
            end
          ' "$payload/package.json"
        )"

        if [ -n "$entrypoint" ]; then
          entrypoint="''${entrypoint#./}"

          if [ ! -e "$payload/$entrypoint" ]; then
            echo "declarative DSH plugin '$name' has a missing entrypoint" >&2
            echo "  package:    $plugin" >&2
            echo "  entrypoint: $entrypoint" >&2
            echo "  expected:   $payload/$entrypoint" >&2
            echo "Build this plugin in a separate derivation before adding it to services.deepseek-harness.plugins." >&2
            exit 1
          fi
        fi

        link="$out/node_modules/$name"
        if [ -e "$link" ] || [ -L "$link" ]; then
          echo "duplicate declarative DSH plugin package name: $name" >&2
          exit 1
        fi
        mkdir -p "$(dirname "$link")"
        ln -s "$payload" "$link"
        printf '%s\t%s\n' "$name" "$payload" >> "$plugin_roots"
        jq --arg name "$name" '. + [$name]' "$names" > "$names.next"
        mv "$names.next" "$names"
      }

      ${lib.concatMapStringsSep "\n" (plugin: "add_plugin ${lib.escapeShellArg (toString plugin)}") cfg.plugins}

      # Resolve dependencies from each package's real store path. A symlink from
      # the profile to a source checkout is realpathed by Node before it searches
      # for bare imports, so profile-level links alone cannot satisfy peers.
      while IFS=$'\t' read -r name package_root; do
        while read -r dependency; do
          [ -n "$dependency" ] || continue
          add_runtime_dependency "$package_root" "$dependency"
        done < <(
          jq -r '((.dependencies // {}) + (.peerDependencies // {}) + (.optionalDependencies // {})) | keys[]' \
            "$package_root/package.json" | sort -u
        )

        # This older plugin imports these names without declaring them, and its
        # schemastery import predates the scoped package name used by DSH.
        if [ "$name" = "dsh-token-billing" ]; then
          add_runtime_dependency "$package_root" "@deepseek-ai/dsh-settings"
          add_runtime_dependency "$package_root" "zod"
          add_runtime_alias "$package_root" "schemastery" "$runtime_modules/@deepseek-ai/schemastery"
        fi
      done < "$plugin_roots"

      jq -n --slurpfile names "$names" '
        {
          name: "dsh-profile-web",
          private: true,
          dependencies: (reduce $names[0][] as $name ({}; .[$name] = "*")),
          dsh: { profile: { bundles: [
            "@deepseek-ai/dsh-base",
            "@deepseek-ai/dsh-web-app"
          # dsh-science bundles the dsh-model-tier entries itself. Keep the
          # companion package in dependencies/node_modules for resolution, but
          # do not apply its identical patch a second time.
          ] + [$names[0][] | select(. != "dsh-model-tier")] } }
        }
      ' > "$out/package.json"
    '';

  profileDir = "${cfg.dataDir}/profiles/web";
  declarativeProfileManifest = "${pluginAssets}/package.json";

  # The profile manifest and its package-manager directory are runtime state.
  # Keep the package contents immutable, but never make a writable DSH path a
  # symlink to the store: pnpm and the profile loader both replace package.json
  # atomically, and pnpm may also unlink/recreate entries below node_modules.
  profilePnpmWorkspace = pkgs.writeText "dsh-declarative-profile-pnpm-workspace.yaml" ''
    packages:
      - .
    nodeLinker: hoisted
    autoInstallPeers: false
  '';

  materializeDeclarativeProfile = pkgs.writeShellScript "dsh-materialize-declarative-profile" ''
    set -eu

    profile=${lib.escapeShellArg profileDir}
    assets=${lib.escapeShellArg (toString pluginAssets)}
    manifest="$profile/package.json"
    workspace="$profile/pnpm-workspace.yaml"
    modules="$profile/node_modules"

    mkdir -p "$profile"

    replace_file() {
      source="$1"
      destination="$2"
      temporary="$destination.dsh-new.$$"
      trap 'rm -f -- "$temporary"' EXIT HUP INT TERM
      install -m 0640 "$source" "$temporary"
      if [ -e "$destination" ] || [ -L "$destination" ]; then
        rm -f -- "$destination"
      fi
      mv -f -- "$temporary" "$destination"
      trap - EXIT HUP INT TERM
    }

    # This is deliberately a copy. DSH is allowed to normalize or rewrite its
    # profile metadata without following a store symlink. Declarative plugin
    # membership is refreshed on every service start from the Nix generation.
    replace_file ${lib.escapeShellArg declarativeProfileManifest} "$manifest"
    replace_file ${lib.escapeShellArg (toString profilePnpmWorkspace)} "$workspace"

    make_directories_writable() {
      # The asset tree lives in /nix/store, so its directory modes are
      # intentionally read-only. Older materializations were made with
      # `cp -a` and may still contain those modes, especially on scoped
      # package directories. Repair only directory permissions: package
      # contents remain store-resident symlinks and are never made mutable.
      find "$1" -type d -exec chmod u+rwx {} +
    }

    if [ -e "$modules" ] && [ ! -L "$modules" ]; then
      # Migrate materializations created before the copy stopped preserving
      # /nix/store directory modes.
      make_directories_writable "$modules"
    fi

    # Make a real, writable node_modules directory and copy only the package
    # symlinks emitted by pluginAssets. Do not preserve store directory modes:
    # the package directories themselves stay in /nix/store, while this tree
    # is the mutable Node resolution surface.
    temporary="$modules.dsh-new.$$"
    rm -rf -- "$temporary"
    mkdir -p "$temporary"
    cp -a --no-preserve=mode,ownership -- "$assets/node_modules/." "$temporary/"
    make_directories_writable "$temporary"
    if [ -e "$modules" ] || [ -L "$modules" ]; then
      rm -rf -- "$modules"
    fi
    mv -f -- "$temporary" "$modules"
    chmod 0750 "$modules"
  '';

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
    "L+ ${cfg.dataDir}/cordis.patch.yml - - - - ${homePatch}"
  ];

  trustedWireGuardAuthority = "10.77.0.1:3080";
in {
  options.services.deepseek-harness = {
    localTrustedHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [trustedWireGuardAuthority];
      description = "Exact host[:port] authorities treated as local-equivalent by privileged APIs and the browser UI.";
    };

    plugins = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [];
      description = ''
        DSH bundle/plugin packages managed by Nix. Each package must expose a
        package.json and a dsh.bundle declaration; it is linked read-only into
        the web profile and never installed by pnpm at runtime.
      '';
    };

    skills = lib.mkOption {
      type = lib.types.listOf lib.types.path;
      default = [];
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
      type = lib.types.enum ["read-only" "workspace-write" "danger-full-access"];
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
      plugins = dshPlugins;
      host = "127.0.0.1";
      trustedHosts = [trustedWireGuardAuthority];
      extraEnvironment = {
        DSH_LOCAL_TRUSTED_HOSTS = lib.concatStringsSep "," cfg.localTrustedHosts;
        DSH_PERMISSION_MODE = cfg.sandbox.defaultMode;
        DSH_BUNDLED_SKILL_DIR = toString declarativeSkills;
        DSH_PLUGIN_MANAGEMENT = "declarative";
        WEB_SETTINGS_NAMESPACES = "*";
      };
    };

    systemd.tmpfiles.rules = profileTmpfiles;

    # Materialize the writable half of the declarative profile immediately
    # before DSH starts. This also migrates the old store symlinks safely and
    # refreshes package links after a Nix generation changes.
    systemd.services.deepseek-harness.preStart = lib.mkBefore ''
      ${materializeDeclarativeProfile}
    '';

    # No runtime npm/pnpm/git path is needed for loading store-resident
    # packages. The DSH package's own hermetic wrapper supplies Node and its
    # native sandbox launcher.

    systemd.services.nginx = {
      wants = ["wireguard-wg0.service"];
      after = ["wireguard-wg0.service"];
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
