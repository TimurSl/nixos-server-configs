#!/usr/bin/env bash
set -euo pipefail

plugin_source=${1:?usage: dsh-jev-compat.sh <plugin-dir> <dsh-node_modules-dir> [node]}
runtime_node_modules=${2:?usage: dsh-jev-compat.sh <plugin-dir> <dsh-node_modules-dir> [node]}
node_bin=${3:-node}
test_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
scratch=${TMPDIR:-/var/lib/hermes/.hermes/cache/scratch}
work=$(mktemp -d "$scratch/dsh-jev-compat.XXXXXX")
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/plugin/node_modules" "$work/home"
cp -a --no-preserve=mode,ownership "$plugin_source"/. "$work/plugin/"
namespace="$work/plugin/node_modules/@deepseek-ai"
if [ ! -d "$namespace" ]; then
  ln -s "$runtime_node_modules/@deepseek-ai" "$namespace"
else
  for peer in cordis schemastery; do
    if [ ! -e "$namespace/$peer" ]; then
      ln -s "$runtime_node_modules/@deepseek-ai/$peer" "$namespace/$peer"
    fi
  done
fi

JEV_PLUGIN_DIR="$work/plugin" \
DSH_HOME="$work/home" \
  "$node_bin" "$test_dir/dsh-jev-compat.mjs"
