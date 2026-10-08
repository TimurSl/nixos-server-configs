# Updated full legacy catalogue; immutable sources, no startup downloads.
# Wired by services/dsh.nix against the locked DSH runtime.
{
  pkgs,
  dshRuntime,
  dshLib,
}: let
  runtimeModules = "${dshRuntime}/libexec/dsh/node_modules";
  github = owner: repo: rev: hash: pkgs.fetchFromGitHub {inherit owner repo rev hash;};

  # Preserve the complete source payload: plugins read relative assets,
  # locales, skills and scripts that cannot be inferred from main alone.
  # Only upstream build caches and dangling node_modules are discarded.
  mkPlugin = {
    pname,
    version,
    src,
    entrypoint,
    depsHash ? null,
    build ? "",
    peers ? [],
    retiredPeers ? [],
    postPrune ? "",
    autoInstallPeers ? true,
  }:
    pkgs.stdenv.mkDerivation ({
        inherit pname version src;
        nativeBuildInputs =
          [pkgs.nodejs_24 pkgs.jq]
          ++ pkgs.lib.optionals (depsHash != null) [pkgs.pnpm_10 pkgs.pnpmConfigHook];
        postPatch =
          pkgs.lib.optionalString (depsHash == null) ''rm -rf node_modules;''
          + pkgs.lib.optionalString (!autoInstallPeers) ''
            printf 'auto-install-peers=false\n' >> .npmrc
          '';
        buildPhase = ''
          runHook preBuild
          set -eu
          linkPeer() {
            name="$1"
            target="${runtimeModules}/$name"
            if [ ! -e "$target" ]; then target="${runtimeModules}/.pnpm/node_modules/$name"; fi
            if [ ! -e "$target" ]; then
              for candidate in "${runtimeModules}"/.pnpm/*/node_modules/"$name"; do
                if [ -e "$candidate" ]; then target="$candidate"; break; fi
              done
            fi
            test -e "$target" || { echo "missing DSH runtime peer: $name" >&2; exit 1; }
            mkdir -p "node_modules/$(dirname "$name")"
            rm -rf "node_modules/$name"
            ln -s "$target" "node_modules/$name"
          }
          ${pkgs.lib.concatMapStringsSep "\n" (peer: "linkPeer ${pkgs.lib.escapeShellArg peer}") peers}
          ${build}
          test -f ${pkgs.lib.escapeShellArg entrypoint}
          ${pkgs.lib.optionalString (depsHash != null) ''
            pnpm prune --prod --ignore-scripts
            ${postPrune}
            ${pkgs.lib.concatMapStringsSep "\n" (peer: "rm -rf node_modules/${pkgs.lib.escapeShellArg peer}") retiredPeers}
            # Replace direct framework dependencies before discarding pnpm's
            # cached framework payloads. prune retains orphan dev packages,
            # including retired DSH names that production code never imports.
            for peer in node_modules/@deepseek-ai/*; do
              [ -e "$peer" ] || [ -L "$peer" ] || continue
              linkPeer "@deepseek-ai/$(basename "$peer")"
            done
            rm -rf node_modules/.pnpm/@deepseek-ai+* node_modules/.pnpm/node_modules/@deepseek-ai
            # Replace remaining nested framework identities with the runtime.
            # Direct and nested production imports must still resolve exactly.
            for modules in node_modules node_modules/.pnpm/node_modules node_modules/.pnpm/*/node_modules; do
              for peer in "$modules"/@deepseek-ai/* "$modules"/react "$modules"/react-dom; do
                [ -e "$peer" ] || [ -L "$peer" ] || continue
                case "$peer" in
                  */@deepseek-ai/*) name="@deepseek-ai/$(basename "$peer")" ;;
                  *) name="$(basename "$peer")" ;;
                esac
                linkPeer "$name"
                if [ "$peer" != "node_modules/$name" ]; then
                  rm -rf "$peer"
                  ln -s "$(readlink "node_modules/$name")" "$peer"
                fi
              done
            done
          ''}
          runHook postBuild
        '';
        installPhase = ''
          runHook preInstall
          mkdir -p "$out"
          cp -a --no-preserve=mode,ownership ./. "$out/"
          rm -rf "$out/.git" "$out/.npm-cache" "$out/.github"
          node ${../scripts/dsh-plugin-import-adapter.mjs} "$out"
          node ${../scripts/dsh-blocked-plugin-adapter.mjs} "$out"
          node ${../scripts/dsh-client-build.mjs} "$out" "${runtimeModules}"
          node ${../scripts/dsh-plugin-manifest.mjs} "$out"
          test -f "$out/${entrypoint}"
          patch="$(jq -er '.dsh.bundle.patch' "$out/package.json")"
          test -f "$out/$patch"
          runHook postInstall
        '';
        dontFixup = true;
      }
      // pkgs.lib.optionalAttrs (depsHash != null) {
        pnpmDeps = pkgs.fetchPnpmDeps {
          inherit pname version src;
          fetcherVersion = 3;
          pnpm = pkgs.pnpm_10;
          hash = depsHash;
          postPatch = pkgs.lib.optionalString (!autoInstallPeers) ''
            printf 'auto-install-peers=false\n' >> .npmrc
          '';
        };
      });

  subscriptions = mkPlugin {
    pname = "dsh-plugin-subscriptions";
    version = "0.9.7";
    src = github "V1ki" "dsh-plugin-subscriptions" "c5cc37fe7ac431dd3dad0821857573b5ac1e7d5b" "sha256-OkzD/fkrBI9+yJuEKxY5eLdtANT4y/xIOkyub4WlyAc=";
    entrypoint = "lib/index.js";
    peers = ["@deepseek-ai/cordis" "@deepseek-ai/schemastery" "@deepseek-ai/dsh-llm" "@deepseek-ai/dsh-session" "@deepseek-ai/dsh-tools" "@deepseek-ai/dsh-brand" "@deepseek-ai/dsh-home-paths" "@deepseek-ai/dsh-attachment" "typescript" "tsdown" "react" "react-dom" "undici"];
    build = ''node node_modules/tsdown/dist/run.mjs -c tsdown.prepare.config.ts'';
  };

  skillPicker = mkPlugin {
    pname = "dsh-skill-picker";
    version = "0.5.28";
    src = github "a735624258" "dsh-skill-picker" "fbce6a313e251e9122c88eecf47c1396fd2cbe64" "sha256-5WC3dUyC8nfoMew4tlPFwBv9BvoR1wfAOH8hAU42UPc=";
    entrypoint = "lib/index.js";
  };

  tierRouter = mkPlugin {
    pname = "dsh-tier-router";
    version = "0.5.0";
    src = github "BruceLanLan" "dsh-tier-router" "6c388142e4c2afc95c65ed068474c8ec3bb20cb5" "sha256-VOz6wU1MmZIzUdVE5Y3sjCGXz/E8MoCa59UNSz1+HXk=";
    entrypoint = "lib/index.js";
  };

  pluginGuide = mkPlugin {
    pname = "dsh-plugin-guide";
    version = "0.3.24";
    src = github "PerryLink" "dsh-plugin-guide" "1e5a8cdc9e953f42d8eb5bb6f698c1da7e28975c" "sha256-WmopdL5P+FXpSm6WAADQeiq9V9xwIYsas1pq7Pueurw=";
    entrypoint = "index.js";
    depsHash = "sha256-rteNJctZMTP77z4qjTu3V6nq8hBmAtpG8WyyP782wkM=";
    build = ''pnpm exec tsdown; test -f dist/dsh-plugin-dev.js'';
  };

  skillManager = mkPlugin {
    pname = "dsh-skill-manager";
    version = "0.3.2";
    src = github "AKS1st" "dsh-skill-manager" "fb452031031ea50a3287292d22b54e765d1039dc" "sha256-DLbFqISJDnr/LbOzS6FtB/3kjza/Xo2XSzI18WH6WmA=";
    entrypoint = "lib/index.js";
    depsHash = "sha256-HjIThmZqCdoK+CHMD2pvYX3mbL3nwrahzsl4EMSSnQo=";
  };

  aegis = mkPlugin {
    pname = "aegis";
    version = "2.12.1";
    src = github "GanyuanRan" "Aegis" "4edf34e6441b1b19c9851657747f6a0d9bb0bdd5" "sha256-b/sZpZinFq0KkGeE5Q11WwpgYwS46tpRW6g8orlkhlc=";
    entrypoint = "extensions/dsh/index.js";
  };

  permissions = mkPlugin {
    pname = "dsh-permissions";
    version = "2.0.2";
    src = github "940842546" "dsh-permissions" "ad84f1d0928396a9597e557b6540f1f6feca2052" "sha256-xGzpHMqQljzRmY0j6J+0GEqrFWOWFlj1BKrD065+e/E=";
    entrypoint = "lib/index.js";
  };

  science = mkPlugin {
    pname = "dsh-science";
    version = "0.2.0";
    src = github "biociao" "dsh-science" "23767ab2f8d7bcf84a0820daa4c6ae79549da000" "sha256-wfJr6UyVukDaEwambfwDrtuvEf2WS1PJYKSDEkSkTH4=";
    entrypoint = "engines/remote-hosts-ui.mjs";
  };

  modelTier = pkgs.runCommand "dsh-model-tier-0.1.0" {nativeBuildInputs = [pkgs.nodejs_24];} ''
    mkdir -p "$out"
    cp -a ${science}/packages/dsh-model-tier/. "$out/"
    chmod -R u+w "$out"
    node ${../scripts/dsh-plugin-manifest.mjs} "$out"
    test -f "$out/package.json"
  '';

  proof = mkPlugin {
    pname = "dsh-proof";
    version = "0.1.0";
    src = github "EvilIrving" "dsh-proof" "7e5fb648ac9361e6705b4e139dda9da8fdb5eaac" "sha256-tdOo1HODYiw4tx9I8hEYvgPju3L32f/J6c9LCUTb0ic=";
    entrypoint = "lib/index.js";
  };

  tokenBilling = mkPlugin {
    pname = "dsh-token-billing";
    version = "0.8.1";
    src = github "2006spy" "dsh-token-billing" "098b9e8164bd66a6f2bdbc204ece186c6ca52060" "sha256-QLMn1pSxSfoaGj6W3Ycvtd5SeJE9Hbk2Fucug46flZY=";
    entrypoint = "lib/index.js";
  };

  filesPlugin = mkPlugin {
    pname = "dsh-files";
    version = "0.5.6";
    src = github "taxueseek" "dsh-files" "55f2b8f15d0b8d6d9106b481fa724a4135c96891" "sha256-Gi/Bk0Svg3JKOfZnJvRxdDPVHn3gnJRGT6/07K3UsGA=";
    entrypoint = "lib/index.js";
    depsHash = "sha256-8+TWvQxedoVQRU1H98O5BgcgZrKsO8tJNcMP6m94Pp4=";
    autoInstallPeers = false;
  };

  pet = mkPlugin {
    pname = "dsh-pet";
    version = "0.4.0";
    src = github "minybear" "DeepSeek-Harness-Pet" "ed48a0bf74bef5ed9b575d4c796495f5aaf6777b" "sha256-3NWEYX4qiGck0/GlX7n0mjC7+H+7HrGv2Ksr8bNAG68=";
    entrypoint = "lib/index.js";
  };

  workspaceSync = mkPlugin {
    pname = "dsh-workspace-sync";
    version = "0.1.0";
    src = github "TimurSl" "dsh-workspace-sync" "5d4861bb982b006815aecb21f7524d6201fce29d" "sha256-uqBTipiTXLsla13SQR1T9t+sTlS6xiDz8ftP0PVn5+c=";
    entrypoint = "lib/src/index.js";
  };

  gitFull = mkPlugin {
    pname = "dsh-git-workspace-plugin";
    version = "0.1.0";
    src = github "TimurSl" "dsh-plugin-git-full" "8b26107febd90bc8dffa4830e8c12f3f3ede6d7e" "sha256-yaISo75keXB+UFCqkqhAqroYsB1oUbbKYJ2Q6xtqsT8=";
    entrypoint = "index.js";
  };

  verifier = mkPlugin {
    pname = "dsh-llm-verifier";
    version = "0.1.0";
    src = github "Web0926" "dsh-llm-verifier" "ce06d928d495b865920aa0b24907a3b8d3ead669" "sha256-n1Ir/JeuihHXMErvGSMrdVrFK3nqTJN8QItJO3qXRRQ=";
    entrypoint = "lib/index.js";
    peers = ["@deepseek-ai/cordis" "@deepseek-ai/schemastery" "@deepseek-ai/dsh-credentials" "@deepseek-ai/dsh-tools" "@deepseek-ai/dsh-user-approval" "@types/node" "typescript"];
    build = ''node node_modules/typescript/bin/tsc -p tsconfig.build.json'';
  };

  antigravity = mkPlugin {
    pname = "dsh-antigravity";
    version = "0.0.4";
    src = github "LiZhenNet" "dsh-antigravity" "94957767c5e247d86cec8833fb1b67f659078af6" "sha256-Y7KCH4d4g7Ul+SRahLOLqv0RyUpyMlZ1SRqeu0XhdRg=";
    entrypoint = "lib/index.js";
  };

  githubPlugin = mkPlugin {
    pname = "dsh-github";
    version = "0.7.19";
    src = github "PerryLink" "dsh-github" "7e95dbbda098ec50e0d1e7f3a943f0383707bad8" "sha256-9N2BC9pUx/5yJ8bVwTg1eCZXCV1MKiEn4V7Ejp6i048=";
    entrypoint = "lib/index.js";
  };

  diffViewer = mkPlugin {
    pname = "dsh-diff-viewer";
    version = "0.2.0";
    src = github "lehhair" "dsh-diff-viewer" "df5f55f721ed5a878767e2dd7e85616785a2ee11" "sha256-+wMAFfDFCfF58Ew0GbhIY+WvUXK0E+dHeeiHFG6jtmk=";
    entrypoint = "lib/index.js";
    depsHash = "sha256-X56DvsisWSLb7elXa6PpS7ug5BSc4n8WiDJFxp7LoLc=";
  };

  betterSidebar = mkPlugin {
    pname = "dsh-better-sidebar";
    version = "0.24.1";
    src = github "omdsh-dev" "DSH-better-sidebar" "e35120f1d9b3773062b68decb4f53a526d6c8baa" "sha256-PKUnyavEQIUU8y0WkEtgK9uCbGpSbRH23/VjCao9/4M=";
    entrypoint = "lib/index.js";
    depsHash = "sha256-U+MQeN4x44P8SFF12G83v2iDF/JxglJQ4t0S/EzwxBI=";
    peers = ["@deepseek-ai/cordis" "@deepseek-ai/dsh-agent" "@deepseek-ai/dsh-client-locale" "@deepseek-ai/dsh-client-ui-conversation" "@deepseek-ai/dsh-client-ui-primitives" "@deepseek-ai/dsh-client-ui-settings" "@deepseek-ai/dsh-client-ui-sidebar-right" "@deepseek-ai/dsh-client-ui-slots" "@deepseek-ai/dsh-host-webserver" "@deepseek-ai/dsh-llm" "@deepseek-ai/dsh-session" "@deepseek-ai/dsh-settings" "@deepseek-ai/dsh-subagent" "@deepseek-ai/dsh-tools" "react" "react-dom"];
    build = ''pnpm run build'';
    # This unmounted no-op companion targets the removed invariant registry.
    retiredPeers = ["@deepseek-ai/dsh-invariants"];
    postPrune = ''
      jq 'del(.peerDependencies["@deepseek-ai/dsh-invariants"], .devDependencies["@deepseek-ai/dsh-invariants"], .exports["./invariant"]) | .files |= map(select(. != "lib/invariant.js"))' package.json > package.json.tmp
      mv package.json.tmp package.json
      rm -f lib/invariant.* lib/types/invariant.*
    '';
  };
in {
  packages = {inherit subscriptions skillPicker tierRouter pluginGuide skillManager aegis permissions science modelTier proof tokenBilling filesPlugin pet workspaceSync gitFull verifier antigravity githubPlugin diffViewer betterSidebar;};
  # Exact original order, including model-tier with bundles=false.
  all = [
    subscriptions
    skillPicker
    tierRouter
    pluginGuide
    skillManager
    aegis
    permissions
    science
    {
      package = modelTier;
      bundles = false;
    }
    proof
    {
      package = tokenBilling;
      aliases = {
        "@deepseek-ai/dsh-settings" = "@deepseek-ai/dsh-settings";
        schemastery = "@deepseek-ai/schemastery";
        zod = "zod";
      };
    }
    filesPlugin
    pet
    workspaceSync
    gitFull
    verifier
    antigravity
    githubPlugin
    diffViewer
    betterSidebar
  ];
}
