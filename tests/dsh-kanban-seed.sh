#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
seed_script="$repo_dir/scripts/seed-jev-kanban.sh"
workspace=$(mktemp -d "${TMPDIR:-/var/lib/hermes/.hermes/cache/scratch}/dsh-kanban-test.XXXXXX")
trap 'rm -rf -- "$workspace"' EXIT

[[ -f "$seed_script" ]] || { echo "missing seed script: $seed_script" >&2; exit 1; }

run_seed() {
  DSH_KANBAN_WORKSPACE_ROOT="$workspace" bash "$seed_script"
}

store="$workspace/DSH-kanban/kanban-store.json"
run_seed
jq -e '
  .schemaVersion == 1
  and (.boards | length == 1)
  and .boards[0].slug == "jev-typesafe"
  and .boards[0].name == "Jev TypeSafe"
  and .boards[0].tasks == []
  and (.boards[0].created_at | type == "number" and . > 0)
' "$store" >/dev/null

# Re-running the pre-start hook must not duplicate the board or rewrite state.
cp "$store" "$workspace/first.json"
run_seed
cmp "$workspace/first.json" "$store"

# Preserve boards/tasks already present and add the project board exactly once.
jq '.boards += [{slug:"keep-me", name:"Existing", created_at:1, tasks:[{id:"t_keep", title:"preserve"}]}]' \
  "$store" > "$workspace/kanban-store.json"
mv "$workspace/kanban-store.json" "$store"
run_seed
jq -e '
  (.boards | length == 2)
  and any(.boards[]; .slug == "jev-typesafe" and .name == "Jev TypeSafe")
  and any(.boards[]; .slug == "keep-me" and .tasks[0].title == "preserve")
' "$store" >/dev/null

# Refuse to replace malformed or structurally invalid stores instead of
# destroying data or leaving the plugin with an unusable board list.
printf '%s\n' '{broken json' > "$store"
if run_seed >/dev/null 2>&1; then
  echo "seed unexpectedly accepted malformed kanban data" >&2
  exit 1
fi
[[ "$(<"$store")" == '{broken json' ]]
printf '%s\n' '{"schemaVersion":1,"boards":[null]}' > "$store"
cp "$store" "$workspace/invalid-structure.json"
if run_seed >/dev/null 2>&1; then
  echo "seed unexpectedly accepted structurally invalid kanban data" >&2
  exit 1
fi
cmp "$workspace/invalid-structure.json" "$store"

# Never follow a pre-existing symlink for the board directory.
mkdir -p "$workspace/symlink-root" "$workspace/outside"
ln -s "$workspace/outside" "$workspace/symlink-root/DSH-kanban"
if DSH_KANBAN_WORKSPACE_ROOT="$workspace/symlink-root" bash "$seed_script" >/dev/null 2>&1; then
  echo "seed unexpectedly followed a symlinked kanban directory" >&2
  exit 1
fi
[[ ! -e "$workspace/outside/kanban-store.json" ]]

echo "Jev TypeSafe kanban seed tests passed"
