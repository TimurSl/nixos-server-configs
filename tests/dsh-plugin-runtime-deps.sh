#!/usr/bin/env bash
set -euo pipefail

assets=${1:?usage: dsh-plugin-runtime-deps.sh <declarative-assets>}
workspace="$assets/payloads/dsh-workspace-sync"

[ -d "$workspace" ]
[ -L "$workspace/node_modules/@deepseek-ai/dsh-tools" ]
[ -e "$workspace/node_modules/@deepseek-ai/dsh-tools/package.json" ]
[ -L "$workspace/node_modules/@deepseek-ai/schemastery" ]
[ -e "$workspace/node_modules/@deepseek-ai/schemastery/package.json" ]

printf 'dsh-workspace-sync runtime dependency links passed\n'
