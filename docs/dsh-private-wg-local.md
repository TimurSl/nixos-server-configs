# DeepSeek Harness: private WireGuard local privileges

The private edge at `http://10.77.0.1:3080` grants local-equivalent Harness access only to the server (`10.77.0.1`) and the workstation (`10.77.0.3`). Other VPN peers are denied. This is an explicit administrative trust grant: either admitted device can change settings and credentials and use the agent's host capabilities.

`services/dsh.nix` creates an immutable copy of the pinned DSH runtime, patches the emitted Connection host/browser predicates with `scripts/dsh-vpn-local.py`, and preserves the declarative plugin guard. The app still binds to `127.0.0.1`. The package build runs `tests/dsh-vpn-local.mjs`; it checks the host bundle, browser bundle, leaf module, same-origin RPC admission and hostile-origin rejection. The patcher runs twice and fails if upstream changes its expected emitted function.

The Jev settings bridge separately requires a loopback socket and an allowlisted forwarding chain. Nginx overwrites `X-Forwarded-For` with the socket client address, rejects unexpected Host/Origin and cross-site requests, and allows only the two `/32` peers. The firewall remains WireGuard-interface-scoped. No public listener or blanket RFC1918 trust is added. Opening the server URL does not change where native directory dialogs or host-side file actions run: they still run on the server.

## Verification and activation

From this repository:

```sh
nix build .#nixosConfigurations.pussy.config.services.deepseek-harness.package --no-link
nix build .#checks.x86_64-linux.dsh-jev-compat --no-link
nix flake check --no-build
sudo nixos-rebuild switch --flake .#pussy
```

After activation, open `http://10.77.0.1:3080` from `10.77.0.3` and hard-refresh to replace cached JavaScript. Confirm Settings/Jev no longer reports loopback-only access. Check same-origin RPC and WebSockets; hostile Origin, unexpected Host, and unapproved VPN peers must remain rejected. A successful build is not activation, and server-side probes are not workstation browser evidence.
