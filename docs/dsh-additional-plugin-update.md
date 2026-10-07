# Additional DSH plugins: 0.2.1-alpha.1 update audit

Audited **2026-10-06 14:01:41 UTC**. This is a source/contract audit with executable source fixtures, not a deployment claim. Machine-readable evidence and pins: `docs/dsh-additional-plugin-update.json`.

## Outcome

Both GitHub default-branch HEADs **already equal the consumer's locked revisions**. No plugin source-lock update is needed at this snapshot. Both need downstream compatibility adaptations for DSH **0.2.1-alpha.1**, revision `5badb15009ae1756c3afe0ae0cef1faafc290ccc`, inspected at `/var/lib/hermes/.hermes/cache/scratch/dsh-upstream-update`.

Created only this report, its JSON companion, and two **new, unapplied** patches:

- `patches/new-dsh-jev-plugin-dsh-021-alpha1.patch`
- `patches/new-dsh-kanban-dsh-021-alpha1.patch`

The existing rc8 Jev patch, consumer flake files, service configuration, existing tests, settings/credential files and live host were not modified. No commit, push, or activation was performed. Other agents' evolving worktree changes are outside this audit.

## Verified upstream pins

| Input | Default branch | Manifest version | Fresh remote HEAD / current lock |
|---|---|---|---|
| `dsh-kanban` | `main` | `1.0.0` | `d69f368e81289422a4d99c5da7ffb342e1f90a84` |
| `dsh-jev-plugin` | `master` | `0.2.1` | `0c2dd315a7e4ba85cad638c041985941f088487c` |

- Kanban NAR hash: `sha256-TLKgbwHsko3dN+eBGcICOsDv5e3QpqmyKk2McKyLmdo=`; `lastModified = 1786855061`; commit timestamp `2026-08-16T12:37:41+08:00`; fetched source `/nix/store/7p3khqf67c4bc7pnd9m7clgpfdy1vf3s-source`.
- Jev NAR hash: `sha256-vfO8LGvxKwH/68QLCnethBKXRitDBTOI7AiqKxJ59qI=`; `lastModified = 1791146718`; commit timestamp `2026-10-04T22:45:18+02:00`; fetched source `/nix/store/v4nb9fqx0bjda8r1744l6780v85ylgm9-source`.

These are **Git HEAD plus source-manifest versions**, not an assertion about npm dist-tags. Kanban checkout has no tags; Jev has `v0.2.1`. Both NAR hashes were returned by `nix flake prefetch` and match `flake.lock` exactly. Inputs remain source-only (`flake = false`).

## Jev: replace the rc8 patch, do not stack it

### Host settings contract changed again

Latest `packages/settings/settings/src/index.ts` exposes `configure`, `describe`, `mutate`, `update`, and `replace`. Neither upstream Jev's `settings.installSection` nor the old downstream patch's `settings.register` exists. Settings forms are now projected from the loaded plugin's **Config schema and profile entry**; only `.volatile()` fields are editable, and validated volatile values are cells read using `.get()`.

The new patch:

1. Marks the ten Jev Config fields volatile and snapshots cell values per tool/bridge/probe/ledger call.
2. Uses `settings.configure({ auto: false }, ctx.fiber)` with an effect-owned disposer; the Config entry owns persistence, not a second registration namespace.
3. Preserves `settings.describe({ redactSecrets: true })`, `settings.mutate('jev', ops, expectedRevision)`, conflict handling, and the fixed bundle profile-entry id `jev`.
4. Does **not** rename credential references, move the ledger, add keys to Config, or modify secrets.

Preserve `id: jev` in `cordis.patch.yml`; the bridge's namespace is this profile entry id, not merely its package name. Keep existing provider/model/limits/data-directory settings. Latest Settings imports a legacy `settings.yaml` into profile entries and renames it to `.imported`; its source explicitly warns that a rejected section remains only in that renamed file. Back up and verify the `jev` section's import/persistence against the real upgraded runtime before activation. Do not delete or blindly rewrite this state.

### Browser surface

`settings.plugin.item` is not a live Settings slot in the new composition. `settings.plugins.tab` exists in `packages/client/ui-settings-plugins/src/client/index.ts` and the current slot catalog. The new patch retains the existing card under a Jev tab, adds its label, removes obsolete `key`, and explicitly injects `@deepseek-ai/dsh-client-ui-settings-plugins` in client manifest metadata.

Jev's `lib/client.js` remains a **browser-only** `window.__ModuleLoader__.load` bundle, not a host ESM import. Host exports remain `lib/index.js`; also retain `lib/ledger.js`, `lib/client.js`, package manifest and Cordis bundle patch. No compile/install hook or registry dependency download is required for these prebuilt source files.

### Credentials, tools, and metadata

Latest `packages/credentials/credentials/src/{index,types}.ts` retains reference-key `resolve`, `describe`, `set`, `unset` and `ResolvedCredential.value`. Jev's POSIX environment-variable reference names remain compatible. Preserve credentials-first resolution, lazy access to the service, environment fallbacks, presence-only browser replies and unchanged `DSH_HOME`/ledger paths. No real credential values were read during this audit.

Jev already declares the mandatory tool `output { schema, render }` contract and forwards execution cancellation to `callJev`. Its upstream tests exercise provider body shape, mocked retry/error paths and ledger accounting; they do not establish actual provider availability.

Latest runtime manifests are Cordis `4.0.5-alpha.1` and Schemastery `3.18.5-alpha.1`. npm's real semver library rejects these against Jev's original stable caret peers; it also rejects DSH `0.2.1-alpha.1` against the original engine range. The patch explicitly allows the two current peer prereleases and sets DSH's engine range to `>=0.2.1-alpha.1`. Do not retain rc8's engine lowering.

### Private bridge defense

The upstream plugin only checks its socket peer; behind Nginx, this mistakes every proxy hop for a local user. The new patch requires a loopback socket **and**, when XFF exists, one exact admitted value: loopback or `10.77.0.1`/`10.77.0.3`. It rejects unknown peers, malformed/non-string values, empty values and **all forwarding chains**. Direct VPN sockets remain rejected. It also rejects malformed/mismatched Host–Origin authorities and `Sec-Fetch-Site: cross-site` before reading settings or credentials; POST-only behavior remains.

The plugin's authority check is defense-in-depth. The edge's exact full Origin allowlist remains the scheme/authority enforcement boundary; do not remove or relax it. Old `tests/dsh-jev-compat.mjs` assumes `settings.register` and accepts a loopback forwarding chain: both expectations must be replaced, not used to certify this update.

## Kanban: inspect and package the real assets

The current repository is **prebuilt plain JavaScript**, with no root package manifest, source build graph or separate generated frontend directory. All runtime assets are under `plugin/`:

- `package.json`: `main` and `exports["."]` point to `./host.js`; `exports["./client"]` points to `./client.js`.
- `index.js`: ESM re-export of `inject`/`apply` from `host.js`; keeping the helper's `entrypoint = "index.js"` is valid, but the declared package resolver entry is **host.js**.
- `host.js`: static host plugin, `/kanban/rpc`, `/kanban/events` upgrade, store/progress persistence, timers, tools, skill and subagent dispatch.
- `client.js`: browser ModuleLoader bundle using React, current `conversation.view` and `shell.overlay` slots, fetch RPC, WebSocket snapshots and polling fallback.
- `skill.js`: imported by host.js, mandatory in the installed package.

The current consumer copies all five files and synthesizes `dsh.bundle.patch` plus the `kanban` insertion row. **Retain that synthesis and all files.** Apply the new patch to the repository root **before** selecting/copying `plugin/*`; patch paths are `plugin/host.js` and `plugin/client.js`. Do not accidentally package only the `index.js` facade or try to import client.js in Node.

### Compatible host seams

Inspected latest source contracts retain:

- `fs.resolve/readText/writeText` (including the fifth write argument carrying sandbox policy), `sandboxPolicy.workspaceRoot/resolve`;
- `agents.currentInitiator/roots`, `subagents.list/start`, result promise and run disposer;
- `llm.listProviders/listModels`, `skills.register`, timers/session events;
- `webServer.register` and `registerUpgrade`;
- tools' mandatory canonical `output.schema/render`, already present in Kanban's final registration adapter.

Do not weaken file sandboxing to make storage work. The deployment must supply its existing absolute workspace root and writable policy; the upstream fallback is a Windows path (`D:/WorkSpace`) and is not a safe Linux deployment default. This audit's fixture verifies the chosen root and forwarded workspace-write policy. Keep the existing board seed and persisted store; the new patch does not change their paths or JSON schema.

### Narrow repairs

1. Kanban's handcrafted signal lacks a native AbortSignal brand and `throwIfAborted`. Current providers use these capabilities (`subagent-acp/src/run.ts`, `subagent-codex/src/run.ts`, in-process driver and agent lifecycle). A source dispatch fixture invoking native `AbortSignal.any` reproduced **`signals[0] is not of type AbortSignal`**. The patch supplies a genuine AbortController signal while retaining Kanban's private `_abort` call sites. Dispatch/cancellation now passes the fixture.
2. Latest Settings has neither `settings.get('locale')` nor `settings/updated`. The patch reads the redacted locale form through `describe()` and reacts to `settings/document-updated`; host injection explicitly waits for Settings.
3. The browser previously only declared `timer` although it immediately read `slots`, silently returning if unavailable. The patch also declares `slots`, preserving both actual current UI seats. Locale remains optional on the browser half; its register/bind/getLocale methods are still present upstream.

Kanban's RPC and upgrade routes retain their existing hostile-Origin rejection. They do not independently implement WireGuard admission; safety depends on the same private edge and loopback bind as before. Native HTTP Origin/upgrade negative fixtures passed. Actual rendered tabs, CSS, reconnect behavior, timers and provider-run completion still require real-runtime/browser checks.

## Invariants the parent integration must retain

`services/dsh.nix` currently supplies the approved security boundary:

- Application binds `127.0.0.1`; no public app listener.
- Nginx listens on `10.77.0.1:3080`; admit **only** `10.77.0.1` and `10.77.0.3`.
- Inbound Host must equal the complete `10.77.0.1:3080` authority; reject wrong/loopback/spoofed hosts.
- Origin is empty or exactly `http://10.77.0.1:3080`; deny cross-site Fetch Metadata.
- Fixed upstream Host and forwarding authority; **overwrite** XFF with `$remote_addr`, not `$proxy_add_x_forwarded_for` or incoming XFF.
- Preserve WebSocket upgrade, disabled buffering and the narrow WG-interface firewall rule.

Keep `.1` and `.3` administrative settings/credential capability, without treating Nginx's loopback socket alone as authorization. A remote source pin or green unit fixture is not evidence that these effective edge rules are active.

## Executed checks and reproducible commands

Scratch checkout/fixtures: `/var/lib/hermes/.hermes/cache/scratch/dsh-additional-audit`.

```sh
nix shell nixpkgs#git -c git ls-remote --symref https://github.com/isolat-3k/dsh-kanban.git HEAD
nix shell nixpkgs#git -c git ls-remote --symref https://github.com/RaulLazaro/dsh-jev-plugin.git HEAD
nix flake prefetch github:isolat-3k/dsh-kanban/d69f368e81289422a4d99c5da7ffb342e1f90a84 --json
nix flake prefetch github:RaulLazaro/dsh-jev-plugin/0c2dd315a7e4ba85cad638c041985941f088487c --json

# Build the actual new schema and cosmokit source, independently of full DSH.
nix shell nixpkgs#esbuild -c esbuild \
  /var/lib/hermes/.hermes/cache/scratch/dsh-upstream-update/vendor/schemastery/src/index.ts \
  --bundle --platform=node --format=esm \
  --alias:@deepseek-ai/cosmokit=/var/lib/hermes/.hermes/cache/scratch/dsh-upstream-update/vendor/cosmokit/src/index.ts \
  --outfile=/var/lib/hermes/.hermes/cache/scratch/dsh-additional-audit/jev/node_modules/@deepseek-ai/schemastery/index.js

nix shell nixpkgs#nodejs_24 -c node --test \
  /var/lib/hermes/.hermes/cache/scratch/dsh-additional-audit/compat.mjs \
  /var/lib/hermes/.hermes/cache/scratch/dsh-additional-audit/kanban-compat.mjs
cd /var/lib/hermes/.hermes/cache/scratch/dsh-additional-audit/jev
nix shell nixpkgs#nodejs_24 -c node --test

nix shell nixpkgs#git -c git -C /var/lib/hermes/.hermes/cache/scratch/dsh-additional-audit/jev-clean \
  apply --check /var/lib/hermes/workspace/nixos-server-configs/patches/new-dsh-jev-plugin-dsh-021-alpha1.patch
nix shell nixpkgs#git -c git -C /var/lib/hermes/.hermes/cache/scratch/dsh-additional-audit/kanban-clean \
  apply --check /var/lib/hermes/workspace/nixos-server-configs/patches/new-dsh-kanban-dsh-021-alpha1.patch
```

Results:

- **8/8** source compatibility/security/browser-registration fixtures passed.
- **51/51** upstream Jev tests passed against real latest Schemastery/Cosmokit.
- Two patches pass `git apply --check` on separate pristine detached worktrees at their exact pins.
- `node --check` passed for Jev host/client and Kanban host/client JavaScript.
- Real npm semver checks: original three ranges rejected current prereleases; patched three ranges accepted them. Semver was loaded from `/nix/store/xkkrna0fgx96iv6zfs1zivz48qmhyj8y-nodejs-slim-24.21.0-npm/lib/node_modules/npm/node_modules/semver` with Node 24.21.0.

Initial compatibility fixtures were deliberately run against unmodified sources and failed on the obsolete Jev settings/client/security behavior and Kanban signal/settings/service-ordering behavior. Initial schema stand-in was then replaced by **real latest schema source**, and final tests above were rerun. Host services remain test doubles matching inspected contracts. Browser tests execute real client bundles in a VM and verify registration, not production DOM rendering. Provider fetches in upstream tests are mocked.

A first patch check found missing terminal newlines introduced by captured diff output; both new patches were corrected and the pristine checks rerun successfully. The environment lacks plain `git`/`node` on PATH, so commands use Nix shells. No lock or service workaround was applied.

## Parent handoff: remaining acceptance gates

1. Keep the two current source pins. Select the new Jev patch **instead of** `dsh-jev-plugin-dsh-rc8.patch`; apply the Kanban patch before source extraction.
2. Bind plugin helper/peer links and declarative asset assembly to the newly built DSH runtime, not the helper's old locked rc8 runtime. Preserve every exported asset and Jev's ledger module.
3. Update the existing rc8 fixture to real current Config/fiber/volatile settings semantics and exact-single-XFF expectations. Run installed-output tests, actual plugin/check derivation builds and declarative profile boot; no package build is claimed here.
4. Verify user settings persistence and legacy Jev section migration, credentials set/unset/presence without disclosure, rendered Jev/Kanban tabs, board CRUD persistence, subagent dispatch/stop/completion, WS reconnect and scheduled tasks against the new runtime.
5. Inspect generated Nginx/systemd output and execute `.1`/`.3` positive plus outsider, spoofed XFF/Host, wrong-port/hostile Origin and WebSocket negative probes before any separately authorized activation.

**Not performed:** consumer lock edits, real plugin Nix builds, full Cordis composition boot, browser rendering, live provider calls or deployment. Those gates belong to the parent integration once the new runtime is produced; source fixtures must not be substituted for them.
