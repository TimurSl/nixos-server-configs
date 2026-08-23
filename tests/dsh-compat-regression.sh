#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
patch_file="$repo_dir/patches/dsh-10-77-local-privileged-hosts.patch"
module_file="$repo_dir/services/dsh.nix"

! rg -q '^@@$' "$patch_file"
nix-instantiate --parse "$module_file" >/dev/null
rg -q 'DSH_LOCAL_TRUSTED_HOSTS' "$patch_file"
rg -q 'DSH_PLUGIN_MANAGEMENT' "$patch_file"
rg -q 'plugin operation failed' "$patch_file"
rg -q 'SANDBOX_MODE_RANK' "$patch_file"
rg -q 'configuration load failed' "$patch_file"
rg -q 'plugins = lib\.mkOption' "$module_file"
rg -q 'deepseek-harness-declarative-plugins' "$module_file"
rg -q 'materializeDeclarativeProfile' "$module_file"
rg -q 'no-preserve=mode,ownership' "$module_file"
rg -q 'find "\$1" -type d -exec chmod u\+rwx' "$module_file"
rg -q 'make_directories_writable "\$modules"' "$module_file"
rg -q 'systemd\.services\.deepseek-harness\.preStart' "$module_file"
! rg -q 'L\+ .*profiles/web/package\.json' "$module_file"
! rg -q 'L\+ .*profiles/web/node_modules' "$module_file"
! rg -q 'builtins\.(pathExists|readFile)' "$module_file"
rg -q 'DSH_BUNDLED_SKILL_DIR' "$module_file"
rg -q 'proxyWebsockets = true;' "$module_file"

if [[ $# -eq 0 ]]; then
  echo "static DSH compatibility checks passed"
  exit 0
fi

package_root=$(realpath "$1")
dsh_root="$package_root/libexec/dsh"
test -x "$package_root/bin/dsh"
test -d "$dsh_root"

# These checks intentionally inspect the built Nix output, not only repository
# TypeScript. They catch a patch that was present in source but omitted from
# the production compilation or browser bundle.
rg -q 'DSH_LOCAL_TRUSTED_HOSTS' "$dsh_root"
rg -q '__DSH_LOCAL_TRUSTED_HOSTS__' "$dsh_root"
rg -q 'ClientModuleSystem' "$dsh_root"
rg -q 'SANDBOX_MODE_RANK|requestedRank' "$dsh_root"
rg -q 'DSH_PLUGIN_MANAGEMENT' "$dsh_root"
rg -q 'plugin operation failed' "$dsh_root/apps/cli"
rg -q 'attemptedPath' "$dsh_root/apps/cli"
rg -q 'client.*modules|ClientModuleSystem' "$dsh_root/packages/client" "$dsh_root/apps/web"
test -f "$dsh_root/apps/cli/config/agent-presets/standard/agent.cordis.yml"

echo "built DSH compatibility checks passed: $package_root"
