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

    # dsh-auth 0.2.3 assumes a FHS layout. NixOS exposes systemctl through
    # /run/current-system/sw/bin instead. Patch every installer action that
    # later executes systemctl, not only the initial service discovery.
    for file in "$libdir"/*.js; do
      ${final.perl}/bin/perl -pi -e \
        's#/(?:run/current-system/sw/)+bin/#/run/current-system/sw/bin/#g; s#(?<![A-Za-z0-9_])(?:/usr)?/bin/(systemctl|id|getent)#'$systemctlDir'/$1#g' \
        "$file"
    done
  '';
}
