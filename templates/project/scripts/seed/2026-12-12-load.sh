#!/usr/bin/env bash
# Loads the seed data in scripts/seed/ for local development and tests. scripts/setup.sh runs it.
#
# The seed data is made up, every record of it: never a client's record, even a changed one.
# The prototype uses the same data, so screens and tests show the same people and things.
#
# For now the template has no database, so "load" means: check each scripts/seed/*.json file
# parses, then copy it to the folder the app reads, $SEED_DATA_DIR (default .local/seed, which
# .gitignore keeps out of git). A project with a local database replaces the copy step with its
# own load into that database, and keeps the parse check. Never point it at a real database.
#
# Running it twice changes nothing: a file whose copy is already the same is left alone.
# Exit 0: loaded. 1: a file did not parse, or the target folder is not inside the repo.
set -uo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd -P)" || exit 1
cd "$root" || exit 1

target="${SEED_DATA_DIR:-.local/seed}"
case "$target" in
  /* | .. | ../* | */.. | */../*) echo "seed: SEED_DATA_DIR must be a folder inside the repo, given as a relative path (got '$target')." >&2; exit 1 ;;
esac

parses() {
  if command -v node >/dev/null 2>&1; then
    node -e 'JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))' "$1" 2>/dev/null
  else
    python3 -I -c 'import json, sys; json.load(open(sys.argv[1], encoding="utf-8"))' "$1" 2>/dev/null
  fi
}

shopt -s nullglob
files=(scripts/seed/*.json)
if [ "${#files[@]}" -eq 0 ]; then
  echo "seed: no seed files in scripts/seed/, nothing to load."
  exit 0
fi

mkdir -p "$target" || { echo "seed: cannot make $target." >&2; exit 1; }
loaded=0; same=0
for f in "${files[@]}"; do
  parses "$f" || { echo "seed: $f is not valid JSON." >&2; exit 1; }
  dest="$target/$(basename "$f")"
  if [ -f "$dest" ] && cmp -s "$f" "$dest"; then
    same=$((same + 1))
  else
    cp "$f" "$dest" || { echo "seed: cannot copy $f to $dest." >&2; exit 1; }
    loaded=$((loaded + 1))
  fi
done
echo "seed: loaded ${loaded} file(s) into $target, ${same} already there."
