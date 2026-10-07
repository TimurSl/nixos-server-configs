# DSH 0.2.1-alpha.1 update status

## Published runtime chain

- `dsh-flakes`: `4f9232e11017af78a22604843bcf0c084fb1796b`.
- `awesome-nixos-dsh`: `70287e283af046f837b3d1e54dbf43b441e167ec`.
- Upstream DSH: `5badb15009ae1756c3afe0ae0cef1faafc290ccc`, version `0.2.1-alpha.1`.
- Verified runtime output: `/nix/store/zmlsl607fi200kn4brc2g8zac06390d5-deepseek-harness-0.2.1-alpha.1`.

The server lock update changes only `awesome-nixos-dsh`, its `dsh-flakes` producer, and `deepseekHarness`. It preserves all nixpkgs pins. The service selects the updated twenty-entry legacy catalogue plus Jev and Kanban. The detailed plugin inventory records the earlier RC8 audit, not successful current-runtime validation of this complete profile.

## Completed checks

The producer package built successfully. Its installed CLI reports `0.2.1-alpha.1`. Native checks passed flock acquisition/contention/reacquisition, full Landlock confinement with allowed and denied writes, immutable ripgrep search, and browser-safe UUID generation without `crypto.randomUUID`. Isolated HTTP smoke retained token/cookie authentication and checked anonymous `401`, bootstrap `303`, and authenticated `200`.

The integration flake's targeted module, profile, catalogue-profile, token-billing alias/resolution, and static proxy checks passed. Its VM check failed twice while waiting for the guest root shell on this host without KVM; it is not a passing VM/live proxy test.

## Code-only fixes and remaining gates

The server profile build exposed stale pnpm framework payloads retained after production pruning, including the removed `@deepseek-ai/dsh-invariants` package. The builder now replaces direct framework dependencies, discards cached framework copies, and rewires remaining nested dependencies to the exact runtime. Better Sidebar's unused invariant companion targets that removed service: its peer requirement, public companion export, and generated companion files are retired while retaining the actual sidebar plugin and bundle.

These last corrections have **not** passed a complete server-profile build. The user explicitly requested stopping builds and continuing with code only. No complete twenty-two-plugin runtime/ABI check, server toplevel build, activation, provider access, or live HTTP/VPN validation is claimed. Publishing the changes does not establish those results.
