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
        's#/(?:run/current-system/sw/)+bin/#/run/current-system/sw/bin/#g; s#(?<![A-Za-z0-9_])(?:/usr)?/bin/(systemctl|id|getent)#'$systemctlDir'/$1#g; s#(?<![A-Za-z0-9_])(?:/usr/sbin|/usr/bin|/sbin|/bin)/(runuser|ss|bash)#'$systemctlDir'/$1#g; s#/usr/lib/dsh-auth/caddy#/var/lib/dsh-auth-caddy-bin/caddy#g' \
        "$file"
    done
  '';
}
