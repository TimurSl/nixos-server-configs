# DSH legacy plugin update inventory

Audited: 2026-10-06T14:06:38.113Z. Baseline: `/nix/store/fpr5cy12v1j30nnlyr11qimj6z0129sr-source/examples/legacy-plugins.nix`.

## Scope and outcome

- **20 catalogue entries from 19 primary repositories**, in the exact legacy order. 12 repository revisions advanced; 7 already equal current upstream HEAD. No repository was unreachable. The original Nix catalogue was independently evaluated with source-capturing mock builders, and its full ordered repository/derived-package list was compared programmatically with the JSON inventory: all 20 entries matched.
- Updated catalogue: `services/dsh-updated-plugins.nix`; machine-readable evidence: `docs/dsh-plugin-update-inventory.json`. The latter contains full manifests, release API responses, remote HEAD output, source hashes/store paths, builds and artifact checks for every entry. Counts are generated from that JSON.
- Same callable parameters `{ pkgs, dshRuntime, dshLib }` and output `{ packages; all; }`. Original package attribute names remain; additional named attributes expose every formerly inline plugin.
- **18/20 derivations built against the existing 0.1.0-rc.8 runtime**. 2 need newer runtime peers; these are explicit blockers, not successful builds. 54 installed JavaScript entrypoint/export checks passed; 0 syntax failures. This does not establish ABI or live compatibility.
- Target runtime HEAD: `5badb15009ae1756c3afe0ae0cef1faafc290ccc` (0.2.1-alpha.1). Its build/profile integration is a separate workstream. Do not activate this catalogue merely because old-runtime builds passed.
- No edits to `services/dsh.nix` or `flake.nix`; the protected subscriptions 0.9.7 override/RC8 RPC patch remains untouched. No commits, push, activation, mutable profiles, credentials or user data operations.

## Pin and build policy

Each repository was queried with `git ls-remote --symref <primary HTTPS remote> HEAD`. The selected pin is the resulting default-branch commit, even when GitHub's latest stable release is older. Every old and new source was fetched using `nix store prefetch-file --json --unpack`; every original source hash matched. New hashes are unpacked-source NAR SHA-256, suitable for `fetchFromGitHub`, not hashes of compressed archives. The latest stable release API response is stored separately; `Not Found` means no published stable release was returned, not that the repository or HEAD was unavailable.

The local package builder preserves complete payloads (skills, templates, guides, locale files, icons, scripts, Python helpers and client chunks), validates entrypoint and bundle-patch existence, and removes upstream build caches/dangling node_modules. For packages needing npm production dependencies, it uses frozen `fetchPnpmDeps` (fetcherVersion 3, pnpm 10), with hashes obtained from actual fixed-output builds, prunes dev dependencies and replaces installed framework identities with the supplied runtime. No downloads or builds happen at service startup. The library was inspected: its pinned public lib exposes `buildPlugin`, not a `githubPlugin` helper. `dshLib` remains an accepted parameter for call-site compatibility; the local full-payload builder avoids truncating upstream resources.

Specific repairs:

- subscriptions: current upstream standalone prepare builds host and browser bundles, linked against the exact supplied runtime, including undici. It does not apply the separate protected RC8 RPC patch; that patch is runtime-specific and must not be transplanted blindly to the new runtime. The standalone prepare script omits the two advertised TypeScript declaration files; JS artifacts exist and pass syntax checks, but declaration-consumer verification remains open.
- GitHub: latest commit already ships lib/client artifacts; use them rather than rebuilding old TypeScript sources with the obsolete runtime. Its upstream manifest name is now scoped (`@perrylink/dsh-github`).
- plugin-guide: upstream now has developer-tool bin entries pointing into absent `dist`; frozen-dependency tsdown build creates these and the installed bin/export targets were checked.
- files: manifest is 0.5.6 (latest published stable release returned v0.5.1); the original pinned manifest was actually 0.3.0 although legacy derivation metadata said 0.2.0. Match its lockfile's `autoInstallPeers: false` using .npmrc in both fetch and build; otherwise pnpm fails with LOCKFILE_CONFIG_MISMATCH.
- skill-manager/diff-viewer: retain committed browser artifacts while installing their pinned production dependencies. Diff-viewer's local monorepo dev links are not shipped after production pruning. Its manifest is now scoped (`@dsh-external/dsh-diff-viewer`); the obsolete `cordis` alias was retired because current compiled artifacts import the scoped runtime directly.
- workspace-sync: remove its checked-in dangling node_modules symlink and .npm-cache; retain lib/src, README and bundle patch.
- science/model-tier: keep both entries; nested model-tier remains `bundles = false` to avoid double activation.
- token-billing: preserve legacy scoped settings/schemastery/zod aliases and full payload. Manifest still advertises <0.2.0 compatibility, so current-runtime behavior is a mandatory gate.
- sidebar: frozen dependency closure, exact runtime peer links, complete upstream tsc+tsdown build including lazy chunks/locales/icon. Existing RC8 lacks the new sidebar-right peer; do not silently fall back to an independent plugin-side DSH runtime.

## Per-entry audit (original enabled order)

### 1. dsh-plugin-subscriptions

- Primary repository: https://github.com/V1ki/dsh-plugin-subscriptions
- Old: `30c08a8a2b13683403e760a93dbe1d6f861e6a41` / manifest version **0.5.0** / `sha256-OPTiSUJYNsvmVp8ijC4ARVbS11odrIhQ+IfCKl45WVI=`.
- New HEAD: `c5cc37fe7ac431dd3dad0821857573b5ac1e7d5b` / manifest version **0.9.7** / `sha256-OkzD/fkrBI9+yJuEKxY5eLdtANT4y/xIOkyub4WlyAc=` (updated).
- Default branch: `main`; latest stable release returned: **v0.9.7**.
- Evidence: https://github.com/V1ki/dsh-plugin-subscriptions/commit/c5cc37fe7ac431dd3dad0821857573b5ac1e7d5b ; https://github.com/V1ki/dsh-plugin-subscriptions/blob/c5cc37fe7ac431dd3dad0821857573b5ac1e7d5b/package.json
- Recipe: upstream standalone prepare builds host/client with exact runtime peers and undici; current runtime ABI verification pending.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/ss1r74nfah81pkv2xqjx7mfn6261w6gz-dsh-plugin-subscriptions-0.9.7`.
- Missing declaration exports: `./lib/index.d.ts`, `./lib/client/index.d.ts`; standalone upstream prepare emits JS only.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 2. dsh-skill-picker

- Primary repository: https://github.com/a735624258/dsh-skill-picker
- Old: `aff4f33ea69f59588dec7fc5847c734452a27b2d` / manifest version **0.2.0** / `sha256-pwUDtR2CgJH4jAoPVLN3hUKTLs6fhkHmj+TWcxFuVak=`.
- New HEAD: `fbce6a313e251e9122c88eecf47c1396fd2cbe64` / manifest version **0.5.28** / `sha256-5WC3dUyC8nfoMew4tlPFwBv9BvoR1wfAOH8hAU42UPc=` (updated).
- Default branch: `main`; latest stable release returned: **v0.5.28**.
- Evidence: https://github.com/a735624258/dsh-skill-picker/commit/fbce6a313e251e9122c88eecf47c1396fd2cbe64 ; https://github.com/a735624258/dsh-skill-picker/blob/fbce6a313e251e9122c88eecf47c1396fd2cbe64/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/8j2khl1prl55bln67p8grb27p1r8cggj-dsh-skill-picker-0.5.28`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 3. dsh-tier-router

- Primary repository: https://github.com/BruceLanLan/dsh-tier-router
- Old: `f8da55b4c599c4c6d3c254aca2bb2cf9c81d37a7` / manifest version **0.4.7** / `sha256-+B97ub4HyeuDme1MfslG2I4VakvWE8N9TY27DJAfr+0=`.
- New HEAD: `6c388142e4c2afc95c65ed068474c8ec3bb20cb5` / manifest version **0.5.0** / `sha256-VOz6wU1MmZIzUdVE5Y3sjCGXz/E8MoCa59UNSz1+HXk=` (updated).
- Default branch: `main`; latest stable release returned: **none (Not Found)**.
- Evidence: https://github.com/BruceLanLan/dsh-tier-router/commit/6c388142e4c2afc95c65ed068474c8ec3bb20cb5 ; https://github.com/BruceLanLan/dsh-tier-router/blob/6c388142e4c2afc95c65ed068474c8ec3bb20cb5/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/03b0zq4p9kw8gw2w7xjpzd054vf3a9nx-dsh-tier-router-0.5.0`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 4. dsh-plugin-guide

- Primary repository: https://github.com/PerryLink/dsh-plugin-guide
- Old: `ec4411abb64836164dca44cca66a7b44a149f982` / manifest version **0.1.2** / `sha256-PB4VZZkgYtG+a8iy/ITefvUsy7vANsFczAwu93/6MGA=`.
- New HEAD: `1e5a8cdc9e953f42d8eb5bb6f698c1da7e28975c` / manifest version **0.3.24** / `sha256-WmopdL5P+FXpSm6WAADQeiq9V9xwIYsas1pq7Pueurw=` (updated).
- Default branch: `main`; latest stable release returned: **v0.3.24**.
- Evidence: https://github.com/PerryLink/dsh-plugin-guide/commit/1e5a8cdc9e953f42d8eb5bb6f698c1da7e28975c ; https://github.com/PerryLink/dsh-plugin-guide/blob/1e5a8cdc9e953f42d8eb5bb6f698c1da7e28975c/package.json
- Recipe: build previously absent dist developer CLI using frozen pnpm closure; guide/templates/bin/locale retained. Frozen pnpm closure hash: `sha256-rteNJctZMTP77z4qjTu3V6nq8hBmAtpG8WyyP782wkM=`.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/8ahs4nfs4a4bpci9vl3p6r405760lajx-dsh-plugin-guide-0.3.24`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 5. dsh-skill-manager

- Primary repository: https://github.com/AKS1st/dsh-skill-manager
- Old: `e5bdac91e6a69545ecccd6b2b1cf284e87cb441a` / manifest version **0.3.0** / `sha256-daUAPD6EGI2UO9sRFQCIzBwkAtBYwmQV4fyRuhq4IH8=`.
- New HEAD: `fb452031031ea50a3287292d22b54e765d1039dc` / manifest version **0.3.2** / `sha256-DLbFqISJDnr/LbOzS6FtB/3kjza/Xo2XSzI18WH6WmA=` (updated).
- Default branch: `main`; latest stable release returned: **none (Not Found)**.
- Evidence: https://github.com/AKS1st/dsh-skill-manager/commit/fb452031031ea50a3287292d22b54e765d1039dc ; https://github.com/AKS1st/dsh-skill-manager/blob/fb452031031ea50a3287292d22b54e765d1039dc/package.json
- Recipe: verified upstream committed artifacts; full payload preserved; frozen pnpm dependency closure + production pruning + host framework replacement. Frozen pnpm closure hash: `sha256-HjIThmZqCdoK+CHMD2pvYX3mbL3nwrahzsl4EMSSnQo=`.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/ka62qqqs7kxzc4ic9fy14vsdsh7w3qx9-dsh-skill-manager-0.3.2`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 6. aegis

- Primary repository: https://github.com/GanyuanRan/Aegis
- Old: `fea84dd545385ebdbe1c7ceab0d2afb8fe9d4600` / manifest version **2.8.5** / `sha256-gJ7PLfeOwthwtK6EfE+cRXX20uQKQi77G7LK2KCI3A0=`.
- New HEAD: `4edf34e6441b1b19c9851657747f6a0d9bb0bdd5` / manifest version **2.12.1** / `sha256-b/sZpZinFq0KkGeE5Q11WwpgYwS46tpRW6g8orlkhlc=` (updated).
- Default branch: `main`; latest stable release returned: **v2.12.1**.
- Evidence: https://github.com/GanyuanRan/Aegis/commit/4edf34e6441b1b19c9851657747f6a0d9bb0bdd5 ; https://github.com/GanyuanRan/Aegis/blob/4edf34e6441b1b19c9851657747f6a0d9bb0bdd5/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/w84x6ydsd9glzpn1cg9988agm2yljhs5-aegis-2.12.1`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 7. dsh-permissions

- Primary repository: https://github.com/940842546/dsh-permissions
- Old: `c9e5e7394df2a30e7c292980729935a3482c7ce8` / manifest version **1.0.9** / `sha256-SmEkk87mxF8WKjHq+s+HfZWl76XPmSlHTMjbxehet2A=`.
- New HEAD: `ad84f1d0928396a9597e557b6540f1f6feca2052` / manifest version **2.0.2** / `sha256-xGzpHMqQljzRmY0j6J+0GEqrFWOWFlj1BKrD065+e/E=` (updated).
- Default branch: `main`; latest stable release returned: **none (Not Found)**.
- Evidence: https://github.com/940842546/dsh-permissions/commit/ad84f1d0928396a9597e557b6540f1f6feca2052 ; https://github.com/940842546/dsh-permissions/blob/ad84f1d0928396a9597e557b6540f1f6feca2052/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/q7lhxxbxg5fmjbi6ahcsz5sqq1ll9qnv-dsh-permissions-2.0.2`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 8. dsh-science

- Primary repository: https://github.com/biociao/dsh-science
- Old: `23767ab2f8d7bcf84a0820daa4c6ae79549da000` / manifest version **0.2.0** / `sha256-wfJr6UyVukDaEwambfwDrtuvEf2WS1PJYKSDEkSkTH4=`.
- New HEAD: `23767ab2f8d7bcf84a0820daa4c6ae79549da000` / manifest version **0.2.0** / `sha256-wfJr6UyVukDaEwambfwDrtuvEf2WS1PJYKSDEkSkTH4=` (unchanged: confirmed current HEAD).
- Default branch: `main`; latest stable release returned: **v0.2.0**.
- Evidence: https://github.com/biociao/dsh-science/commit/23767ab2f8d7bcf84a0820daa4c6ae79549da000 ; https://github.com/biociao/dsh-science/blob/23767ab2f8d7bcf84a0820daa4c6ae79549da000/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/snkaza33cp1a7a2y9yx076i6x4k43nnb-dsh-science-0.2.0`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 9. dsh-model-tier (nested package; bundles=false)

- Primary repository: https://github.com/biociao/dsh-science ; directory `packages/dsh-model-tier`
- Old: `23767ab2f8d7bcf84a0820daa4c6ae79549da000` / manifest version **0.1.0** / `sha256-wfJr6UyVukDaEwambfwDrtuvEf2WS1PJYKSDEkSkTH4=`.
- New HEAD: `23767ab2f8d7bcf84a0820daa4c6ae79549da000` / manifest version **0.1.0** / `sha256-wfJr6UyVukDaEwambfwDrtuvEf2WS1PJYKSDEkSkTH4=` (unchanged: confirmed current HEAD).
- Default branch: `main`; latest stable release returned: **v0.2.0**.
- Evidence: https://github.com/biociao/dsh-science/commit/23767ab2f8d7bcf84a0820daa4c6ae79549da000 ; https://github.com/biociao/dsh-science/blob/23767ab2f8d7bcf84a0820daa4c6ae79549da000/package.json ; https://github.com/biociao/dsh-science/blob/23767ab2f8d7bcf84a0820daa4c6ae79549da000/packages/dsh-model-tier/package.json
- Recipe: copy the complete nested model-tier payload; bundles=false is preserved to prevent duplicate activation.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/m29nszbg89m7cdma1xikppk1x9v13lrw-dsh-model-tier-0.1.0`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 10. dsh-proof

- Primary repository: https://github.com/EvilIrving/dsh-proof
- Old: `7e5fb648ac9361e6705b4e139dda9da8fdb5eaac` / manifest version **0.1.0** / `sha256-tdOo1HODYiw4tx9I8hEYvgPju3L32f/J6c9LCUTb0ic=`.
- New HEAD: `7e5fb648ac9361e6705b4e139dda9da8fdb5eaac` / manifest version **0.1.0** / `sha256-tdOo1HODYiw4tx9I8hEYvgPju3L32f/J6c9LCUTb0ic=` (unchanged: confirmed current HEAD).
- Default branch: `main`; latest stable release returned: **none (Not Found)**.
- Evidence: https://github.com/EvilIrving/dsh-proof/commit/7e5fb648ac9361e6705b4e139dda9da8fdb5eaac ; https://github.com/EvilIrving/dsh-proof/blob/7e5fb648ac9361e6705b4e139dda9da8fdb5eaac/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/9hg39nmq9fjydl0jnh1ggnyn6darj37m-dsh-proof-0.1.0`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 11. dsh-token-billing

- Primary repository: https://github.com/2006spy/dsh-token-billing
- Old: `91ccbce56de941e9de186db72ed48152bf81a802` / manifest version **0.7.0** / `sha256-99OAXgd5R6gWF9YChzQcF+AEmvmsOZ/mGyq6RSoIH6I=`.
- New HEAD: `098b9e8164bd66a6f2bdbc204ece186c6ca52060` / manifest version **0.8.1** / `sha256-QLMn1pSxSfoaGj6W3Ycvtd5SeJE9Hbk2Fucug46flZY=` (updated).
- Default branch: `main`; latest stable release returned: **v0.8.1**.
- Evidence: https://github.com/2006spy/dsh-token-billing/commit/098b9e8164bd66a6f2bdbc204ece186c6ca52060 ; https://github.com/2006spy/dsh-token-billing/blob/098b9e8164bd66a6f2bdbc204ece186c6ca52060/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/6c41nrgw17qikmxn50xpjrq9rpw8v5a5-dsh-token-billing-0.8.1`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 12. dsh-files

- Primary repository: https://github.com/taxueseek/dsh-files
- Old: `a5d8d3452b6b9f00396ba976ca416d6f07acf78c` / manifest version **0.3.0** / `sha256-DzkO1MQ1RJKo0kjyGmoxqLusJA+tIFisBrfYlKmq8gA=`.
- New HEAD: `55f2b8f15d0b8d6d9106b481fa724a4135c96891` / manifest version **0.5.6** / `sha256-Gi/Bk0Svg3JKOfZnJvRxdDPVHn3gnJRGT6/07K3UsGA=` (updated).
- Default branch: `main`; latest stable release returned: **v0.5.1**.
- Evidence: https://github.com/taxueseek/dsh-files/commit/55f2b8f15d0b8d6d9106b481fa724a4135c96891 ; https://github.com/taxueseek/dsh-files/blob/55f2b8f15d0b8d6d9106b481fa724a4135c96891/package.json
- Recipe: verified upstream committed artifacts; full payload preserved; frozen pnpm dependency closure + production pruning + host framework replacement. Frozen pnpm closure hash: `sha256-8+TWvQxedoVQRU1H98O5BgcgZrKsO8tJNcMP6m94Pp4=`.
- Build: **blocked** against existing 0.1.0-rc.8 runtime.
- Exact blocker: `missing DSH runtime peer: @deepseek-ai/dsh-util-crypto`.
- Remaining verification: missing DSH runtime peer: @deepseek-ai/dsh-util-crypto Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 13. @minybear/dsh-pet

- Primary repository: https://github.com/minybear/DeepSeek-Harness-Pet
- Old: `ed48a0bf74bef5ed9b575d4c796495f5aaf6777b` / manifest version **0.4.0** / `sha256-3NWEYX4qiGck0/GlX7n0mjC7+H+7HrGv2Ksr8bNAG68=`.
- New HEAD: `ed48a0bf74bef5ed9b575d4c796495f5aaf6777b` / manifest version **0.4.0** / `sha256-3NWEYX4qiGck0/GlX7n0mjC7+H+7HrGv2Ksr8bNAG68=` (unchanged: confirmed current HEAD).
- Default branch: `main`; latest stable release returned: **none (Not Found)**.
- Evidence: https://github.com/minybear/DeepSeek-Harness-Pet/commit/ed48a0bf74bef5ed9b575d4c796495f5aaf6777b ; https://github.com/minybear/DeepSeek-Harness-Pet/blob/ed48a0bf74bef5ed9b575d4c796495f5aaf6777b/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/q2pjh2v0z2h768i9kkp6ynlbx023gfhf-dsh-pet-0.4.0`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 14. dsh-workspace-sync

- Primary repository: https://github.com/TimurSl/dsh-workspace-sync
- Old: `5d4861bb982b006815aecb21f7524d6201fce29d` / manifest version **0.1.0** / `sha256-uqBTipiTXLsla13SQR1T9t+sTlS6xiDz8ftP0PVn5+c=`.
- New HEAD: `5d4861bb982b006815aecb21f7524d6201fce29d` / manifest version **0.1.0** / `sha256-uqBTipiTXLsla13SQR1T9t+sTlS6xiDz8ftP0PVn5+c=` (unchanged: confirmed current HEAD).
- Default branch: `master`; latest stable release returned: **none (Not Found)**.
- Evidence: https://github.com/TimurSl/dsh-workspace-sync/commit/5d4861bb982b006815aecb21f7524d6201fce29d ; https://github.com/TimurSl/dsh-workspace-sync/blob/5d4861bb982b006815aecb21f7524d6201fce29d/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/4nirawmvmy84f1kyndzj05sk4v8v2bfk-dsh-workspace-sync-0.1.0`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 15. dsh-git-workspace-plugin

- Primary repository: https://github.com/TimurSl/dsh-plugin-git-full
- Old: `8b26107febd90bc8dffa4830e8c12f3f3ede6d7e` / manifest version **0.1.0** / `sha256-yaISo75keXB+UFCqkqhAqroYsB1oUbbKYJ2Q6xtqsT8=`.
- New HEAD: `8b26107febd90bc8dffa4830e8c12f3f3ede6d7e` / manifest version **0.1.0** / `sha256-yaISo75keXB+UFCqkqhAqroYsB1oUbbKYJ2Q6xtqsT8=` (unchanged: confirmed current HEAD).
- Default branch: `master`; latest stable release returned: **none (Not Found)**.
- Evidence: https://github.com/TimurSl/dsh-plugin-git-full/commit/8b26107febd90bc8dffa4830e8c12f3f3ede6d7e ; https://github.com/TimurSl/dsh-plugin-git-full/blob/8b26107febd90bc8dffa4830e8c12f3f3ede6d7e/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/acl3vsvm827105mrasnwrmz75qb76r65-dsh-git-workspace-plugin-0.1.0`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 16. dsh-llm-verifier

- Primary repository: https://github.com/Web0926/dsh-llm-verifier
- Old: `ce06d928d495b865920aa0b24907a3b8d3ead669` / manifest version **0.1.0** / `sha256-n1Ir/JeuihHXMErvGSMrdVrFK3nqTJN8QItJO3qXRRQ=`.
- New HEAD: `ce06d928d495b865920aa0b24907a3b8d3ead669` / manifest version **0.1.0** / `sha256-n1Ir/JeuihHXMErvGSMrdVrFK3nqTJN8QItJO3qXRRQ=` (unchanged: confirmed current HEAD).
- Default branch: `main`; latest stable release returned: **none (Not Found)**.
- Evidence: https://github.com/Web0926/dsh-llm-verifier/commit/ce06d928d495b865920aa0b24907a3b8d3ead669 ; https://github.com/Web0926/dsh-llm-verifier/blob/ce06d928d495b865920aa0b24907a3b8d3ead669/package.json
- Recipe: tsc source build against exact runtime peers; python helper retained.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/6k4s622dny8wlbwj0achpmlflyf82r19-dsh-llm-verifier-0.1.0`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 17. dsh-antigravity

- Primary repository: https://github.com/LiZhenNet/dsh-antigravity
- Old: `94957767c5e247d86cec8833fb1b67f659078af6` / manifest version **0.0.4** / `sha256-Y7KCH4d4g7Ul+SRahLOLqv0RyUpyMlZ1SRqeu0XhdRg=`.
- New HEAD: `94957767c5e247d86cec8833fb1b67f659078af6` / manifest version **0.0.4** / `sha256-Y7KCH4d4g7Ul+SRahLOLqv0RyUpyMlZ1SRqeu0XhdRg=` (unchanged: confirmed current HEAD).
- Default branch: `main`; latest stable release returned: **none (Not Found)**.
- Evidence: https://github.com/LiZhenNet/dsh-antigravity/commit/94957767c5e247d86cec8833fb1b67f659078af6 ; https://github.com/LiZhenNet/dsh-antigravity/blob/94957767c5e247d86cec8833fb1b67f659078af6/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/a7h87ixvnc8qdmpcxxpnnwyy99qbpcrp-dsh-antigravity-0.0.4`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 18. @perrylink/dsh-github

- Primary repository: https://github.com/PerryLink/dsh-github
- Old: `3e8b094f50d57339b0854aa0cafa0627d9ab4d84` / manifest version **0.6.4** / `sha256-DHh/d9HjbPnJRHP0HbprRsS/CXs6gZpovGaeDS6lCwM=`.
- New HEAD: `7e95dbbda098ec50e0d1e7f3a943f0383707bad8` / manifest version **0.7.19** / `sha256-9N2BC9pUx/5yJ8bVwTg1eCZXCV1MKiEn4V7Ejp6i048=` (updated).
- Default branch: `main`; latest stable release returned: **v0.7.19**.
- Evidence: https://github.com/PerryLink/dsh-github/commit/7e95dbbda098ec50e0d1e7f3a943f0383707bad8 ; https://github.com/PerryLink/dsh-github/blob/7e95dbbda098ec50e0d1e7f3a943f0383707bad8/package.json
- Recipe: verified upstream committed artifacts; full payload preserved.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/kk0f9m9way8m2ql6g5px672184d3c3y5-dsh-github-0.7.19`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 19. @dsh-external/dsh-diff-viewer

- Primary repository: https://github.com/lehhair/dsh-diff-viewer
- Old: `d576c00cc7db52695d69f86142d4454380fed236` / manifest version **0.1.1** / `sha256-1OHb9NSFcYWh1d8froFraT7HwAeyU4+i+ru945y2jE8=`.
- New HEAD: `df5f55f721ed5a878767e2dd7e85616785a2ee11` / manifest version **0.2.0** / `sha256-+wMAFfDFCfF58Ew0GbhIY+WvUXK0E+dHeeiHFG6jtmk=` (updated).
- Default branch: `master`; latest stable release returned: **v0.2.0**.
- Evidence: https://github.com/lehhair/dsh-diff-viewer/commit/df5f55f721ed5a878767e2dd7e85616785a2ee11 ; https://github.com/lehhair/dsh-diff-viewer/blob/df5f55f721ed5a878767e2dd7e85616785a2ee11/package.json
- Recipe: verified upstream committed artifacts; full payload preserved; frozen pnpm dependency closure + production pruning + host framework replacement. Frozen pnpm closure hash: `sha256-X56DvsisWSLb7elXa6PpS7ug5BSc4n8WiDJFxp7LoLc=`.
- Build: **built** against existing 0.1.0-rc.8 runtime. Output: `/nix/store/brlkz97zxy5ckyygc669zgd299q8f97v-dsh-diff-viewer-0.2.0`.
- Remaining verification: Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

### 20. dsh-better-sidebar

- Primary repository: https://github.com/omdsh-dev/DSH-better-sidebar
- Old: `3b1898f9cb74edf4ca542ff84430eaf346dd05f4` / manifest version **0.17.1** / `sha256-FyZnSuZCgnMcCs1k7iaTddYBQ3pY+JdoNHdZWksvg8M=`.
- New HEAD: `e35120f1d9b3773062b68decb4f53a526d6c8baa` / manifest version **0.24.1** / `sha256-PKUnyavEQIUU8y0WkEtgK9uCbGpSbRH23/VjCao9/4M=` (updated).
- Default branch: `main`; latest stable release returned: **v0.24.1**.
- Evidence: https://github.com/omdsh-dev/DSH-better-sidebar/commit/e35120f1d9b3773062b68decb4f53a526d6c8baa ; https://github.com/omdsh-dev/DSH-better-sidebar/blob/e35120f1d9b3773062b68decb4f53a526d6c8baa/package.json
- Recipe: upstream complete tsc + tsdown build, locale/icon/lazy chunks preserved; frozen pnpm closure. Frozen pnpm closure hash: `sha256-U+MQeN4x44P8SFF12G83v2iDF/JxglJQ4t0S/EzwxBI=`.
- Build: **blocked** against existing 0.1.0-rc.8 runtime.
- Exact blocker: `missing DSH runtime peer: @deepseek-ai/dsh-client-ui-sidebar-right`.
- Remaining verification: missing DSH runtime peer: @deepseek-ai/dsh-client-ui-sidebar-right Build/profile assembly and host/client ABI checks against runtime HEAD 5badb15009ae1756c3afe0ae0cef1faafc290ccc (0.2.1-alpha.1). Live private-UI activation, settings/data migration and provider access are not verified; no service state was touched.

## Reproduction and integration gate

Parse and format the new file directly (it is deliberately not imported into the protected service yet):

```sh
nix-instantiate --parse services/dsh-updated-plugins.nix
nix shell nixpkgs#alejandra -c alejandra --check services/dsh-updated-plugins.nix
```

For standalone builds, import the host's locked nixpkgs, bind `dshRuntime` to the intended package, import the pinned awesome library with that exact runtime, and import this catalogue by its absolute path. Then build every `catalogue.packages.<attribute>` (JSON records the attribute names). Do not rely on a Git flake to see untracked files, and do not stage/commit the parent's in-progress edits just to make evaluation work.

Before wiring `all` into the host: build every package with the new runtime; materialize a disposable declarative profile with the full ordered list; check all framework/peer resolution, host imports, browser client factories/platform module imports, bundle patch application, scoped-name changes and absence of duplicate model-tier activation. In particular, old plugins exposing dsh-client-runtime/settings contracts and old compatibility ranges may need actual ABI adapters; a source pin or node --check does not prove that. Validate subscriptions RPC on the new runtime separately from the protected RC8 patch. Back up and explicitly verify profile/settings/session migration on a disposable copy before any live switch. Verify provider credentials and state under the service identity without printing secrets. No destructive cleanup of old profile or sessions is authorized.

This audit stops at local catalogue/package evidence. No system/profile activation or live data migration is claimed.
