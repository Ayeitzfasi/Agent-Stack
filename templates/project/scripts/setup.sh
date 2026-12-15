#!/usr/bin/env bash
# Sets up a workspace of this project: secrets, dependencies, seed data, then the checks once.
# Orca runs it in every new workspace (orca.yaml, scripts.setup), and every worker runs it as
# its first step. Running it twice changes nothing, so a second run costs only time.
#
#   bash scripts/setup.sh
#
# What it does, in order (cheap checks first, so a missing secret stops it before the install):
#   0. Waits while another setup run works in this workspace (a lock in .local/setup.lock).
#   1. Secrets. Links .env to this Mac's secrets file, ~/.zeroe-agentic/secrets/<repo>/.env
#      (the folder under $ZEROE_AGENTIC_DIR instead, when that is set). <repo> is the name in
#      the origin remote's URL, or the main checkout's folder name with no remote, or
#      $ZEROE_REPO_NAME when set. Every variable marked "# required" in .env.example must have
#      a value there; a missing one stops setup with the variable's name. Values are never
#      printed. docs/2026-12-12-secrets.md lists the names and where they live.
#   2. Dependencies. npm ci --ignore-scripts from package-lock.json (no install scripts run),
#      skipped when node_modules already matches the lockfile.
#   3. Seed data. Loads scripts/seed/ (made-up data only) with scripts/seed/2026-12-12-load.sh.
#   4. Checks. Runs scripts/check.sh once.
#
# It writes only inside this workspace, plus the .env link, which points out of it. It never
# overwrites a real .env file, never makes or changes the secrets folder (/setup-mac makes it),
# and never deletes anything.
#
# Exit 0: set up and the checks passed. 1: stopped, or the checks failed (the reason is the
# last line on stderr).
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd -P)" || exit 1
cd "$root" || exit 1

say() { echo "setup: $*"; }
stop() { echo "setup: STOPPED. $*" >&2; exit 1; }

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d ' ' -f 1
  else shasum -a 256 "$1" | cut -d ' ' -f 1; fi
}

# True when anyone but the owner may read, write or enter the path.
not_private() {
  [ -n "$(find "$1" -maxdepth 0 \( -perm -g=r -o -perm -g=w -o -perm -g=x -o -perm -o=r -o -perm -o=w -o -perm -o=x \) -print 2>/dev/null)" ]
}

repo_name() {
  local name url common
  if [ -n "${ZEROE_REPO_NAME:-}" ]; then
    name="$ZEROE_REPO_NAME"
  elif url="$(git remote get-url origin 2>/dev/null)" && [ -n "$url" ]; then
    name="${url%/}"; name="${name##*/}"; name="${name##*:}"; name="${name%.git}"
  elif common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && [ -n "$common" ]; then
    name="$(basename "$(dirname "$common")")"
  else
    name="$(basename "$root")"
  fi
  case "$name" in
    '' | . | .. | *[!A-Za-z0-9._-]*) stop "Cannot tell this repo's name safely (got '$name'). Set ZEROE_REPO_NAME to the repo's name and run again." ;;
  esac
  printf '%s\n' "$name"
}

# The names .env.example marks required: a variable line straight after a "# required" comment.
required_names() {
  [ -f .env.example ] || return 0
  awk '
    /^#[[:space:]]*required([^A-Za-z0-9_]|$)/ { req = 1; next }
    /^[A-Za-z_][A-Za-z0-9_]*=/ { if (req) { split($0, a, "="); print a[1] } req = 0; next }
    { req = 0 }
  ' .env.example
}

# True when the secrets file gives NAME a value that is not empty (quotes alone count as empty).
has_value() {
  local line value
  line="$(grep -E "^(export[[:space:]]+)?$1=" "$2" | tail -n 1)" || return 1
  value="${line#*=}"
  value="$(printf '%s' "$value" | tr -d "\"' \t\r")"
  [ -n "$value" ]
}

# --- 0. One setup at a time -------------------------------------------------------------------
# Orca starts setup in a new workspace's terminal and returns at once, so the worker's own first
# step can start a second run while Orca's is still installing. The second waits for the first
# (up to $SETUP_LOCK_WAIT seconds, default 1800), then finds everything done. A lock left by a
# run that died is taken over.
lock=".local/setup.lock"
mkdir -p .local || stop "Cannot make .local/ in the workspace."
waited=0; wait_max="${SETUP_LOCK_WAIT:-1800}"
until mkdir "$lock" 2>/dev/null; do
  holder="$(cat "$lock/pid" 2>/dev/null)"
  if [ -n "$holder" ] && ! kill -0 "$holder" 2>/dev/null; then
    say "taking over a lock left by setup run $holder, which has ended."
    rm -f "$lock/pid"; rmdir "$lock" 2>/dev/null
    continue
  fi
  [ "$waited" -eq 0 ] && say "another setup run${holder:+ ($holder)} is working in this workspace; waiting for it to finish."
  [ "$waited" -ge "$wait_max" ] && stop "Another setup run${holder:+ ($holder)} is still working after ${wait_max}s. Let it finish, or end it, then run again."
  sleep 2; waited=$((waited + 2))
done
echo "$$" > "$lock/pid"
trap 'rm -f "$lock/pid"; rmdir "$lock" 2>/dev/null' EXIT

# --- 1. Secrets -------------------------------------------------------------------------------
name="$(repo_name)" || exit 1
secrets_dir="${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}/secrets/$name"
secrets_file="$secrets_dir/.env"
required="$(required_names)"

if [ -L .env ]; then
  [ "$(readlink .env)" = "$secrets_file" ] \
    || stop ".env links to $(readlink .env), not to this repo's secrets file $secrets_file. Check which is right, point the link at the secrets file, and run again."
elif [ -e .env ]; then
  stop ".env is a real file in the workspace. Secrets live only in $secrets_file: move its values there, remove this .env yourself, and run again. Setup never overwrites it."
fi

if [ -f "$secrets_file" ]; then
  for d in "$secrets_dir" "$secrets_file"; do
    not_private "$d" && stop "$d can be read by other users of this Mac. Make it private (chmod 700 on the folder, chmod 600 on the file) and run again."
  done
  for var in $required; do
    has_value "$var" "$secrets_file" \
      || stop "Missing secret $var: $secrets_file has no value for it. Add it there (docs/2026-12-12-secrets.md says where it comes from) and run again."
  done
  if [ -L .env ]; then
    say ".env already links to the secrets file."
  else
    ln -s "$secrets_file" .env || stop "Could not link .env to $secrets_file."
    say "linked .env to the secrets file."
  fi
else
  first="$(printf '%s\n' "$required" | sed -n '1p')"
  [ -z "$first" ] \
    || stop "Missing secret $first: there is no secrets file at $secrets_file. The owner makes it (docs/2026-12-12-secrets.md), then run again."
  say "no secrets file at $secrets_file, and .env.example marks no variable required, so .env is not linked."
fi

# --- 2. Dependencies --------------------------------------------------------------------------
if [ -f package-lock.json ]; then
  command -v npm >/dev/null 2>&1 || stop "npm is not installed. Install Node (the version package.json's engines names) and run again."
  # The stamp sits in .local/, not node_modules/, because check.sh's own npm ci empties node_modules.
  stamp=".local/setup-lockfile-sha256"
  want="$(sha256 package-lock.json)"
  if [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$want" ] && [ -f node_modules/.package-lock.json ]; then
    say "dependencies already installed from this package-lock.json."
  else
    say "installing dependencies from package-lock.json (npm ci --ignore-scripts)."
    npm ci --ignore-scripts --no-audit --no-fund \
      || stop "npm ci did not finish. Check the network, and that package-lock.json matches package.json."
    printf '%s\n' "$want" > "$stamp" || stop "Could not write $stamp."
  fi
elif [ -f package.json ]; then
  stop "package.json has no package-lock.json beside it. Run npm install, commit the lockfile, and run again."
else
  say "no package.json, so there is nothing to install."
fi

# --- 3. Seed data -----------------------------------------------------------------------------
if [ -f scripts/seed/2026-12-12-load.sh ]; then
  bash scripts/seed/2026-12-12-load.sh || stop "The seed data did not load; see above."
else
  say "no seed loader at scripts/seed/2026-12-12-load.sh, so no seed data is loaded."
fi

# --- 4. Checks, once --------------------------------------------------------------------------
say "running scripts/check.sh once."
if ! bash scripts/check.sh; then
  echo "setup: the workspace is set up, but scripts/check.sh failed; see above." >&2
  exit 1
fi
say "done."
