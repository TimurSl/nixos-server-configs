#!/usr/bin/env bash
set -euo pipefail

plugin_source=${1:?usage: dsh-jev-compat.sh <plugin-dir> <dsh-node_modules-dir> [node]}
runtime_node_modules=${2:?usage: dsh-jev-compat.sh <plugin-dir> <dsh-node_modules-dir> [node]}
node_bin=${3:-node}
# Resolve before changing directories; existing flake positional arguments stay unchanged.
plugin_source=$(cd -- "$plugin_source" && pwd)
runtime_node_modules=$(cd -- "$runtime_node_modules" && pwd)
test_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
scratch=${TMPDIR:-/var/lib/hermes/.hermes/cache/scratch}
work=$(mktemp -d "$scratch/dsh-jev-compat.XXXXXX")
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/plugin/node_modules" "$work/home"
cp -a --no-preserve=mode,ownership "$plugin_source"/. "$work/plugin/"
# A source checkout may carry audit dependencies. Never let those shadow the
# runtime under test. This private copy is the only tree changed by the check.
rm -rf -- "$work/plugin/node_modules/@deepseek-ai"
ln -s "$runtime_node_modules/@deepseek-ai" "$work/plugin/node_modules/@deepseek-ai"

JEV_PLUGIN_DIR="$work/plugin" \
DSH_NODE_MODULES="$runtime_node_modules" \
DSH_HOME="$work/home" \
  "$node_bin" --test "$test_dir/dsh-jev-compat.mjs" "$test_dir/dsh-jev-plugin-compat.mjs"
