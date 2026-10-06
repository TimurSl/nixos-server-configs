#!/usr/bin/env bash
set -euo pipefail

: "${DSH_KANBAN_WORKSPACE_ROOT:?DSH_KANBAN_WORKSPACE_ROOT must name the DSH workspace}"
case "$DSH_KANBAN_WORKSPACE_ROOT" in
  /*) ;;
  *) echo "seed-jev-kanban: workspace root must be absolute" >&2; exit 2 ;;
esac

store_dir="$DSH_KANBAN_WORKSPACE_ROOT/DSH-kanban"
store="$store_dir/kanban-store.json"
if [[ -L "$store_dir" || ( -e "$store_dir" && ! -d "$store_dir" ) ]]; then
  echo "seed-jev-kanban: refusing non-directory store path: $store_dir" >&2
  exit 1
fi
mkdir -p -- "$store_dir"
if [[ -L "$store" || ( -e "$store" && ! -f "$store" ) ]]; then
  echo "seed-jev-kanban: refusing non-regular store path: $store" >&2
  exit 1
fi

# Same-directory temporary file + rename makes updates atomic. DSH's systemd
# unit runs this hook before starting the plugin, so the store cannot be
# concurrently mutated by the kanban process during this merge.
tmp=$(mktemp "$store_dir/.kanban-store.json.XXXXXX")
trap 'rm -f -- "$tmp"' EXIT
created_at=$(date +%s%3N)

if [[ -e "$store" ]]; then
  if ! jq -e '
    type == "object"
    and (.boards | type == "array")
    and (.boards | all(.[];
      type == "object"
      and (.slug | type == "string")
      and (.name | type == "string")
      and (.tasks | type == "array")
      and (.tasks | all(.[]; type == "object"))
    ))
  ' "$store" >/dev/null; then
    echo "seed-jev-kanban: refusing invalid store; existing data was not changed" >&2
    exit 1
  fi
  if jq -e --arg slug "jev-typesafe" '.boards | any(.[]; .slug == $slug)' "$store" >/dev/null; then
    exit 0
  fi
  jq --argjson created_at "$created_at" \
    '.boards += [{slug:"jev-typesafe", name:"Jev TypeSafe", created_at:$created_at, tasks:[]}]' \
    "$store" > "$tmp"
else
  jq -n --argjson created_at "$created_at" \
    '{schemaVersion:1, boards:[{slug:"jev-typesafe", name:"Jev TypeSafe", created_at:$created_at, tasks:[]}]}' \
    > "$tmp"
fi

chmod 0600 "$tmp"
mv -f -- "$tmp" "$store"
trap - EXIT
