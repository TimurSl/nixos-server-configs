# Builder UI

A small front-end for Hydra. Add a flake, and the server builds everything in its
`hydraJobs` and puts the result into the binary cache.

- UI: <http://10.77.0.1:3301> (WireGuard only)
- Hydra (details): <http://10.77.0.1:3300>
- Binary cache (Harmonia): <http://10.77.0.1:5050>

## What it shows

- **Left**: every flake Hydra knows about, not only the ones added here, with its
  state in one line.
- **Right**: the selected flake. What went wrong and how to fix it, progress and
  live log of the running build, all packages with build time and cache size,
  earlier versions.
- **Top**: whether anything can be built at all. If no builder is connected or the
  disk is full, a red bar says so.

**Add flake** looks for `flake.nix` and `hydraJobs` before adding anything
(GitHub, GitLab, Codeberg). **Client setup** has the steps below with the real
cache key filled in.

## How it works

- Flakes added here are jobsets of the Hydra project `inputs`. Hydra does the
  evaluation, building and logs.
- Builds run on `services.hydra-builder` (see `services/build-server.nix`). Hydra no
  longer uses `nix.buildMachines`: without this agent the queue is never worked off.
- State comes from Hydra's REST API, from the queue runner's `/status` (port 3302,
  local only) and from the cache's narinfo files.
- Error texts are read from `/jobset/…/errors`. The plain `/jobset/…` JSON always
  has an empty `errormsg`, even when the last evaluation failed.
- Progress is read from the log (`[12/340]` from ninja, `[ 42%]` from make). Time
  left comes from the last successful build of the same package.
- **Rebuild when the repository changes** makes Hydra check every 5 minutes.
- On boot, `builder-ui-hydra-user.service` creates (or refreshes) the Hydra admin
  account `builder-ui`. Its random password is kept in
  `/var/lib/builder-ui/hydra-password` and never leaves the server.
- Anyone on the VPN can use the UI. There is no login, the same as the dashboard.

## Client setup

### 1. Join the VPN

Add the device as a peer in `system/wireguard.nix` and bring the tunnel up.

### 2. Use the binary cache

Get the public key on the server:

```sh
cat /var/lib/nix-cache-key/public
```

NixOS (`configuration.nix`, then `sudo nixos-rebuild switch`):

```nix
nix.settings = {
  extra-substituters = [ "http://10.77.0.1:5050" ];
  extra-trusted-public-keys = [ "pussy-cache-1:<key from above>" ];
  connect-timeout = 5; # don't hang when you're off the VPN
  fallback = true;     # build locally if the cache is unreachable
};
```

Other Linux or macOS: append the same settings to `/etc/nix/nix.conf`
(`key = value` form), then restart `nix-daemon`.

Check that it works:

```sh
curl http://10.77.0.1:5050/nix-cache-info
```

### 3. Give your flake a `hydraJobs` output

```nix
outputs = { self, nixpkgs, ... }: {
  # ...your existing outputs...
  hydraJobs = {
    my-pc = self.nixosConfigurations.my-pc.config.system.build.toplevel;
    inherit (self) packages;
  };
};
```

Public URLs (`github:`, `gitlab:`, `git+https://`) work out of the box. Private
repositories need the server's `hydra` user to have access, e.g. an SSH deploy key.

### 4. Add it and build

Press **Add flake**, paste the URL and wait for the green check mark.
Then rebuild the client from **the same commit** (shown next to the URL):

```sh
sudo nixos-rebuild switch --flake .#my-pc
```

Cache hits only happen for exactly the same derivations. Anything that differs
from the built commit is compiled locally.

### 5. (Optional) Use the server as a remote builder

On the client, print root's key (create one if needed):

```sh
sudo test -f /root/.ssh/id_ed25519 || sudo ssh-keygen -t ed25519 -N "" -f /root/.ssh/id_ed25519
sudo cat /root/.ssh/id_ed25519.pub
```

Put it into `builderKey` in `services/build-server.nix` and deploy the server.
Then on the client:

```nix
nix.distributedBuilds = true;
nix.settings.builders-use-substitutes = true;
nix.buildMachines = [{
  hostName = "pussy-builder";
  sshUser = "builder";
  sshKey = "/root/.ssh/id_ed25519";
  protocol = "ssh-ng";
  system = "x86_64-linux";
  maxJobs = 3;
  speedFactor = 2;
  supportedFeatures = [ "big-parallel" "benchmark" ];
}];
programs.ssh.extraConfig = ''
  Host pussy-builder
    HostName 10.77.0.1
    Port 2267
'';
```

Trust the host key once and test:

```sh
sudo sh -c 'ssh-keyscan -p 2267 -t ed25519 10.77.0.1 >> /root/.ssh/known_hosts'
sudo nix store info --store ssh-ng://pussy-builder   # older Nix: nix store ping
```

The `builder` account can only run `nix-daemon --stdio`, so the key gives no shell.
