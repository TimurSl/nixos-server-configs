final: prev: {
  dsh-auth-nixos-patch = final.writeShellScriptBin "dsh-auth-nixos-patch" ''
        set -eu

        runtime="''${1:?runtime directory is required}"
        libdir="$runtime/node_modules/dsh-auth/lib/installer"
        systemctlDir="/run/current-system/sw/bin"

        if [ ! -d "$libdir" ]; then
          printf 'dsh-auth runtime is missing: %s\n' "$libdir" >&2
          exit 1
        fi

        # dsh-auth 0.2.3 assumes a FHS layout. NixOS exposes runtime tools through
        # /run/current-system/sw/bin and has no writable /usr/lib. Patch every
        # installer action, not only the initial service discovery.
        for file in "$libdir"/*.js; do
          ${final.perl}/bin/perl -pi -e \
            's#/(?:run/current-system/sw/)+bin/#/run/current-system/sw/bin/#g; s#(?<![A-Za-z0-9_])(?:/usr)?/bin/(systemctl|id|getent)#'$systemctlDir'/$1#g; s#(?<![A-Za-z0-9_])(?:/usr/sbin|/usr/bin|/sbin|/bin)/(runuser|ss|bash)#'$systemctlDir'/$1#g; s#/usr/lib/dsh-auth/caddy#/var/lib/dsh-auth-caddy-bin/caddy#g; s#/etc/systemd/system/#/run/systemd/system/#g; s#\\[\\x27enable\\x27,\\s*\\x27(?:--runtime\\x27,\\s*)?--now\\x27,#\\[\\x27enable\\x27, \\x27--runtime\\x27, \\x27--now\\x27,#g' \
            "$file"
        done

        # Migrate ownership records written before the NixOS Caddy path existed.
        # Only the known managed Caddy paths are changed; secrets are untouched.
        legacyBinary="/usr/lib/dsh-auth/caddy"
        migratedBinary="/var/lib/dsh-auth-caddy-bin/caddy"
        if [ -f "$legacyBinary" ] && [ ! -e "$migratedBinary" ]; then
          install -d -m 0755 -o root -g root "$(dirname "$migratedBinary")"
          mv "$legacyBinary" "$migratedBinary"
        fi
        if [ -s /etc/dsh-auth/install-state.json ]; then
          ${final.nodejs_24}/bin/node --input-type=module - /etc/dsh-auth/install-state.json <<'NODE'
    import { existsSync, readFileSync, renameSync, writeFileSync } from 'node:fs'

    const statePath = process.argv[2]
    const legacyRoot = '/usr/lib/dsh-auth'
    const migratedRoot = '/var/lib/dsh-auth-caddy-bin'
    const legacySystemdRoot = '/etc/systemd/system'
    const migratedSystemdRoot = '/run/systemd/system'
    const state = JSON.parse(readFileSync(statePath, 'utf8'))
    let changed = false

    const migrate = value => {
      if (typeof value !== 'string') return value
      if (value === legacyRoot) {
        changed = true
        return migratedRoot
      }
      if (!value.startsWith(`''${legacyRoot}/`)) return value
      changed = true
      return `''${migratedRoot}/''${value.slice (legacyRoot.length + 1)}`
    }

    const migrateSystemd = value => {
      if (typeof value !== 'string') return value
      if (value === legacySystemdRoot) {
        changed = true
        return migratedSystemdRoot
      }
      if (!value.startsWith(`''${legacySystemdRoot}/`)) return value
      changed = true
      return `''${migratedSystemdRoot}/''${value.slice (legacySystemdRoot.length + 1)}`
    }

    if (state.paths !== null && typeof state.paths === 'object') {
      for (const key of ['caddyBinary', 'caddyBinaryDirectory']) {
        if (key in state.paths) state.paths[key] = migrate(state.paths[key])
      }
    }
    if (Array.isArray(state.createdPaths)) state.createdPaths = state.createdPaths.map(migrate)
    if (state.paths !== null && typeof state.paths === 'object') {
      for (const key of ['caddyUnitFile', 'systemdDropInDirectory', 'systemdDropInFile']) {
        if (key in state.paths) state.paths[key] = migrateSystemd(state.paths[key])
      }
    }
    if (Array.isArray(state.createdPaths)) state.createdPaths = state.createdPaths.map(migrateSystemd)

    // A failed Caddy activation can preserve an installing state after the
    // rollback has already removed the generated unit. Do not make the next
    // recovery attempt fail on `systemctl disable` for that absent unit.
    if (state.status === 'installing' && state.activation?.caddyActivationAttempted === true) {
      const caddyUnit = state.paths?.caddyUnitFile
      if (typeof caddyUnit === 'string' && !existsSync(caddyUnit)) {
        state.activation.caddyActivationAttempted = false
        changed = true
      }
    }

    if (changed) {
      const temporary = `''${statePath}.nixos-migration.tmp`
      writeFileSync(temporary, `''${JSON.stringify(state, null, 2)}\n`, { mode: 0o600 })
      renameSync(temporary, statePath)
    }
    NODE
        fi
  '';
}
