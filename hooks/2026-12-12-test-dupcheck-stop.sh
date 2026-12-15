#!/bin/bash
# Test for hooks/2026-12-12-dupcheck-stop.sh, the duplicate-code Stop hook.
# Builds a throwaway git repo with an origin/main, a worker branch and a package.json with a
# dupcheck script, plus stand-ins on PATH: a fake jscpd in node_modules/.bin that reports a new
# clone when a file holds the marker PLANTED-COPY, a fake npm that runs it, a fake node, and a
# fake orca whose worker list says whether this terminal is a worker. Nothing is installed, no
# network is used, and the real orca is never called.
# Checks: it blocks a worker on a planted copy, passes on a clean branch, does nothing without a
# dupcheck script, on main, for a coordinator or a person, or once already sent back, and fails
# open with a note when Node, jscpd or origin/main is missing or Orca cannot answer.
# Run it from anywhere:  hooks/2026-12-12-test-dupcheck-stop.sh

HERE=$(cd "$(dirname "$0")" && pwd -P)
HOOK="$HERE/2026-12-12-dupcheck-stop.sh"
BASH_BIN=$(command -v bash)

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-dupcheck-stop-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)

passes=0 fails=0
check() {   # name, expected, actual
  if [ "$2" = "$3" ]; then passes=$((passes + 1)); printf 'OK    | %s | expected: %s | actual: %s\n' "$1" "$2" "$3"
  else fails=$((fails + 1)); printf 'WRONG | %s | expected: %s | actual: %s\n' "$1" "$2" "$3"; fi
}

# Tools the hook may use, and nothing else, so "no node" really means no node on PATH.
TOOLS="$TMP/tools"; STUBS="$TMP/stubs"; ORCA_DIR="$TMP/orca-bin"
mkdir -p "$TOOLS" "$STUBS" "$ORCA_DIR"
for t in git jq grep cat sh; do
  p=$(command -v "$t") || { echo "WRONG | $t is needed by this test and is not installed"; exit 1; }
  ln -s "$p" "$TOOLS/$t"
done

# Fake node: only has to exist.
printf '#!/bin/sh\nexit 0\n' >"$STUBS/node"
# Fake npm: "npm run --silent dupcheck" runs the project's jscpd stand-in.
printf '#!/bin/sh\n[ "$1 $2 $3" = "run --silent dupcheck" ] || exit 9\nexec ./node_modules/.bin/jscpd\n' >"$STUBS/npm"
# Fake orca: worker-list answers from $TMP/worker-answer.
printf '#!/bin/sh\n[ "$1 $2" = "orchestration worker-list" ] || exit 9\nexec cat "%s/worker-answer"\n' "$TMP" >"$ORCA_DIR/orca"
chmod +x "$STUBS/node" "$STUBS/npm" "$ORCA_DIR/orca"

worker_json() {   # the terminal Orca lists as a worker
  printf '{"ok":true,"result":{"workers":[{"terminal":"%s","terminalState":"running","dispatchId":"ctx_1"}],"nextCursor":null}}\n' "$1" >"$TMP/worker-answer"
}

# The project: main with one file, origin/main pointing at it, and a worker branch.
R="$TMP/repo"
mkdir -p "$R/src" "$R/node_modules/.bin"
git -C "$R" init -q -b main
git -C "$R" config user.email test@example.com
git -C "$R" config user.name test
printf '{\n  "name": "p",\n  "scripts": {\n    "dupcheck": "jscpd --baseline-from-ref origin/main --fail-on-new-clones 0 --no-tips --reporters ai ."\n  }\n}\n' >"$R/package.json"
printf 'node_modules/\n' >"$R/.gitignore"
printf 'export const a = 1;\n' >"$R/src/a.ts"
git -C "$R" add -A && git -C "$R" commit -q -m base
git -C "$R" update-ref refs/remotes/origin/main HEAD
git -C "$R" checkout -q -b session-01-x1-demo
printf '#!/bin/sh\nif grep -rl PLANTED-COPY src >/dev/null 2>&1; then echo "1 new clone: src/b.ts:1-9 copies src/a.ts:1-9"; exit 1; fi\necho "0 new clones"\n' >"$R/node_modules/.bin/jscpd"
chmod +x "$R/node_modules/.bin/jscpd"

# hook <cwd> <stop_hook_active> [VAR=value ...]: runs the hook with only the given environment
# and prints its stdout.
hook() {
  local cwd=$1 act=$2; shift 2
  printf '{"cwd":"%s","stop_hook_active":%s,"hook_event_name":"Stop"}' "$cwd" "$act" \
    | env -i HOME="$TMP" "$@" "$BASH_BIN" "$HOOK"
}
# worker <cwd> [stop_hook_active]: as an Orca worker on terminal term_w, with Node and npm.
worker() { hook "$1" "${2:-false}" PATH="$STUBS:$TOOLS" ORCA_TERMINAL_HANDLE=term_w ORCA_CLI_BIN_DIR="$ORCA_DIR"; }
verdict() {   # block, note or pass, from the hook's stdout
  case "$1" in
    *'"decision":"block"'*) echo block ;;
    *'"systemMessage"'*) echo note ;;
    "") echo pass ;;
    *) echo "other: $1" ;;
  esac
}
has() { case "$1" in *"$2"*) echo yes ;; *) echo no ;; esac; }

echo "== a worker"
worker_json term_w
check "clean branch passes" pass "$(verdict "$(worker "$R")")"
printf 'export const b = 1; // PLANTED-COPY\n' >"$R/src/b.ts"
out=$(worker "$R")
check "planted copy blocks" block "$(verdict "$out")"
check "the block reason carries jscpd's list" yes "$(has "$out" 'src/b.ts:1-9')"
check "a subfolder as cwd still blocks" block "$(verdict "$(worker "$R/src")")"
check "already sent back once (stop_hook_active) passes" pass "$(verdict "$(worker "$R" true)")"

echo "== who is asking"
worker_json term_other
check "a coordinator (handle not on the worker list) passes" pass "$(verdict "$(worker "$R")")"
printf '{"ok":true,"result":{"workers":[{"terminal":"term_w","terminalState":"released"}],"nextCursor":null}}\n' >"$TMP/worker-answer"
check "a released worker passes" pass "$(verdict "$(worker "$R")")"
check "a person's own session (no Orca handle) passes" pass \
  "$(verdict "$(hook "$R" false PATH="$STUBS:$TOOLS" ORCA_CLI_BIN_DIR="$ORCA_DIR")")"
printf 'not json\n' >"$TMP/worker-answer"
check "Orca's answer unreadable: fails open with a note" note "$(verdict "$(worker "$R")")"
check "no orca command at all: fails open with a note" note \
  "$(verdict "$(hook "$R" false PATH="$STUBS:$TOOLS" ORCA_TERMINAL_HANDLE=term_w)")"
worker_json term_w

echo "== where it does nothing"
git -C "$R" checkout -q main
check "on main it passes" pass "$(verdict "$(worker "$R")")"
git -C "$R" checkout -q session-01-x1-demo
cp "$R/package.json" "$TMP/package.json.keep"
printf '{\n  "name": "p",\n  "scripts": {\n    "test": "true"\n  }\n}\n' >"$R/package.json"
check "no dupcheck script: passes" pass "$(verdict "$(worker "$R")")"
mv "$R/package.json" "$TMP/package.json.none"
check "no package.json: passes" pass "$(verdict "$(worker "$R")")"
cp "$TMP/package.json.keep" "$R/package.json"
mkdir -p "$TMP/notrepo"
check "not a git repo: passes" pass "$(verdict "$(worker "$TMP/notrepo")")"

echo "== fails open"
out=$(hook "$R" false PATH="$TOOLS" ORCA_TERMINAL_HANDLE=term_w ORCA_CLI_BIN_DIR="$ORCA_DIR")
check "no Node on PATH: a note, not a block" note "$(verdict "$out")"
check "the note says Node is missing" yes "$(has "$out" 'Node is not installed')"
mv "$R/node_modules/.bin/jscpd" "$TMP/jscpd.keep"
check "no jscpd in node_modules: a note, not a block" note "$(verdict "$(worker "$R")")"
mv "$TMP/jscpd.keep" "$R/node_modules/.bin/jscpd"
git -C "$R" update-ref -d refs/remotes/origin/main
check "no origin/main: a note, not a block" note "$(verdict "$(worker "$R")")"
git -C "$R" update-ref refs/remotes/origin/main main
check "with everything back, the planted copy blocks again" block "$(verdict "$(worker "$R")")"

echo "== the script"
if [ -x "$HOOK" ]; then r=yes; else r=no; fi
check "the hook is executable" yes "$r"
if bash -n "$HOOK"; then r=yes; else r=no; fi
check "bash -n passes" yes "$r"

echo
echo "$passes passed, $fails failed"
[ "$fails" -eq 0 ]
