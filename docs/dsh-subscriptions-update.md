# Subscription plugin and the Codex model catalog

The host selects `dsh-plugin-subscriptions` 0.9.7 at upstream revision `c5cc37fe7ac431dd3dad0821857573b5ac1e7d5b`, replacing the legacy catalogue's 0.5.0 package without upgrading the whole DSH runtime. Its source is hash-pinned in `services/dsh.nix`. Undici is linked from the pinned host's dependency closure rather than downloaded during service startup.

Codex discovery now presents the stable official CLI version resolved from public npm metadata, with bounded lookup, caching and a last-good/fallback version. Subscription credentials are not sent to npm. The upstream regression suite covers version-gated GPT-6 discovery and manual catalog refresh. No model is fabricated in the static catalog: actual model visibility and inference still depend on the account's server-side access.

The installed rc.8 Connection has `rpc.intercept`, not the newer exact Fetch route API. `patches/dsh-subscriptions-rc8-rpc.patch` adapts the new plugin's auth endpoints to that shared-channel interceptor with a local authority gate; current Fetch-route hosts retain their original path. The integration test imports the built host plugin, loads its browser factory with platform-module stubs, and exercises real rc.8 Connection over HTTP with isolated credential state. Local/VPN admission and adjacent-peer rejection are asserted. This is not a real account inference test or a full browser UI test.

## Verify

```sh
nix build .#checks.x86_64-linux.dsh-subscriptions-compat --no-link
nix build .#nixosConfigurations.pussy.config.services.deepseek-harness.declarativePlugins.assets --no-link
nix flake check --no-build
```

Activate the configuration with `sudo nixos-rebuild switch --flake .#pussy`, then hard-refresh the browser. In Settings → Subscriptions, use **Refresh model lists (all subscriptions)** and select the GPT-6 model actually returned for the logged-in account. A non-empty configured `models.codex` catalogue intentionally disables discovery and must be cleared if automatic discovery is desired. No stored subscriptions, credentials or catalog caches are deleted by this update.
