# Deployment-specific configuration for the standalone awesome-nixos-dsh module.
#
# Service lifecycle, loopback listener, hardening, and declarative profile
# materialization are owned by the imported flake module. This host selects
# the full, pinned legacy plugin catalogue and keeps its private WireGuard edge.
{
  awesome-nixos-dsh,
  config,
  dsh-kanban,
  dsh-jev-plugin,
  lib,
  pkgs,
  ...
}: let
  system = pkgs.stdenv.hostPlatform.system;
  upstreamDsh = awesome-nixos-dsh.inputs.dsh-flakes.packages.${system}.default;
  privateDsh =
    pkgs.runCommand "deepseek-harness-private-wg-${upstreamDsh.version}" {
      nativeBuildInputs = [pkgs.python3];
      passthru.version = upstreamDsh.version;
    } ''
        mkdir -p "$out"
        cp -a --no-preserve=ownership ${upstreamDsh}/. "$out/"
      chmod -R u+w "$out"
        python ${../scripts/dsh-vpn-local.py} "$out" ${upstreamDsh}
        python ${../scripts/dsh-vpn-local.py} "$out" ${upstreamDsh}
        "$out/bin/dsh" --version
    '';
  updatedPlugins = import ./dsh-updated-plugins.nix {
    inherit pkgs;
    dshRuntime = upstreamDsh;
    dshLib = awesome-nixos-dsh.lib.${system};
  };
  legacyPlugins = updatedPlugins.all;
  legacyPluginPackage = entry:
    if lib.isAttrs entry && entry ? package
    then entry.package
    else entry;
  legacyPluginName = entry:
    (builtins.fromJSON (builtins.readFile "${legacyPluginPackage entry}/package.json")).name;
  workspaceSyncEntry = builtins.head (
    builtins.filter (entry: legacyPluginName entry == "dsh-workspace-sync") legacyPlugins
  );
  workspaceSyncSource = legacyPluginPackage workspaceSyncEntry;
  # The pinned workspace-sync source carries a dangling node_modules symlink
  # to the build-time DSH store path. Preserve the package, but remove that
  # stale link so declarative profile assembly can install its peer links from
  # the exact runtime used by the service.
  workspaceSyncClean = pkgs.runCommand "dsh-workspace-sync-clean" {} ''
    mkdir -p "$out"
    cp -a --no-preserve=mode,ownership ${workspaceSyncSource}/. "$out/"
    if [ -L "$out/node_modules" ] || [ -e "$out/node_modules" ]; then
      rm -rf "$out/node_modules"
    fi
  '';
  legacyPluginsFixed =
    map (
      entry:
        if legacyPluginName entry == "dsh-workspace-sync"
        then {
          package = workspaceSyncClean;
        }
        else entry
    )
    legacyPlugins;
  kanbanManifest = builtins.fromJSON (builtins.readFile "${dsh-kanban}/plugin/package.json");
  kanbanPatched = pkgs.applyPatches {
    name = "dsh-kanban-${kanbanManifest.version}-dsh-021-alpha1";
    src = dsh-kanban;
    patches = [../patches/new-dsh-kanban-dsh-021-alpha1.patch];
  };
  kanbanSource =
    pkgs.runCommand "dsh-kanban-source-${kanbanManifest.version}" {
      nativeBuildInputs = [pkgs.jq];
    } ''
      mkdir -p "$out"
      cp -a ${kanbanPatched}/plugin/{client.js,host.js,index.js,skill.js,package.json} "$out/"
      ${pkgs.jq}/bin/jq '. + { dsh: ((.dsh // {}) + { bundle: { patch: "cordis.patch.yml" } }) }' \
        "$out/package.json" > "$out/package.json.tmp"
      mv "$out/package.json.tmp" "$out/package.json"
      cat > "$out/cordis.patch.yml" <<'YAML'
      - insert:
          - id: kanban
            name: dsh-kanban
      YAML
    '';
  kanbanPlugin = awesome-nixos-dsh.lib.${system}.buildPlugin {
    pname = "dsh-kanban";
    version = kanbanManifest.version;
    src = kanbanSource;
    entrypoint = "index.js";
    extraInstallFiles = ["host.js" "client.js" "skill.js"];
  };
  jevManifest = builtins.fromJSON (builtins.readFile "${dsh-jev-plugin}/package.json");
  jevSource = pkgs.applyPatches {
    name = "${jevManifest.name}-${jevManifest.version}-dsh-021-alpha1";
    src = dsh-jev-plugin;
    patches = [../patches/new-dsh-jev-plugin-dsh-021-alpha1.patch];
  };
  jevPlugin =
    (awesome-nixos-dsh.lib.${system}.buildPlugin {
      pname = jevManifest.name;
      version = jevManifest.version;
      src = jevSource;
      entrypoint = "lib/index.js";
      buildPeerLinks = ["@deepseek-ai/cordis" "@deepseek-ai/schemastery"];
      extraInstallFiles = ["README.md" "LICENSE"];
    }).overrideAttrs (old: {
      postInstall =
        (old.postInstall or "")
        + ''
          node ${../scripts/dsh-plugin-manifest.mjs} "$out"
        '';
    });
  seedJevKanban = pkgs.writeShellApplication {
    name = "seed-jev-typesafe-kanban";
    runtimeInputs = [pkgs.coreutils pkgs.jq];
    text = builtins.readFile ../scripts/seed-jev-kanban.sh;
  };
in {
  services.deepseek-harness = {
    enable = true;
    plugins = legacyPluginsFixed ++ [kanbanPlugin jevPlugin];
    declarativePlugins.dshPackage = privateDsh;

    wireguardProxy = {
      enable = true;
      interface = "wg0";
      listenAddress = "10.77.0.1";
      port = 3080;
      authority = "10.77.0.1:3080";
      allowedSourceCidrs = ["10.77.0.1/32" "10.77.0.3/32"];
    };
  };

  # This edge grants local privileges: validate the client, not its supplied
  # forwarding chain, and keep the original same-origin authority intact.
  services.nginx.appendHttpConfig = lib.mkAfter ''
    map $http_origin $dsh_private_origin_allowed {
      default 0;
      "" 1;
      "http://10.77.0.1:3080" 1;
    }
  '';
  services.nginx.virtualHosts."10.77.0.1".locations."/".extraConfig = lib.mkForce ''
    allow 10.77.0.1;
    allow 10.77.0.3;
    deny all;
    if ($http_host != "10.77.0.1:3080") { return 421; }
    if ($dsh_private_origin_allowed = 0) { return 403; }
    if ($http_sec_fetch_site = "cross-site") { return 403; }
    proxy_set_header Host 10.77.0.1:3080;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $remote_addr;
    proxy_set_header X-Forwarded-Host 10.77.0.1:3080;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_buffering off;
  '';

  # Seed a project board in the same workspace selected by the service's
  # sandbox policy. mkAfter guarantees profile setup runs first; this hook only
  # creates the Jev board when it is absent and preserves all existing cards.
  systemd.services.deepseek-harness.preStart = lib.mkAfter ''
    DSH_KANBAN_WORKSPACE_ROOT=${lib.escapeShellArg config.services.deepseek-harness.workspaceDir} \
      ${seedJevKanban}/bin/seed-jev-typesafe-kanban
  '';

  # pnpm resolves git-hosted legacy plugins by spawning external git.
  # Extend, rather than replace, the module-provided PATH.
  systemd.services.deepseek-harness.path = [pkgs.git pkgs.gh];
}
