#!/bin/bash
# Test for the session register hook's project, client and branch fields (decisions 26 and 30).
# Prints one line per check:  OK|WRONG | check
# Exits 1 if any check is wrong. Run it from anywhere:
#   hooks/2026-12-06-test-session-register.sh
#
# Everything happens in one mktemp folder, deleted at the end: made-up git repos with made-up
# remotes, and a register under ZEROE_AGENTIC_DIR. No network, no real ~/.zeroe-agentic.
# The rest of the hook's start-line behaviour is tested by skills/restore-sessions/2026-12-06-test-restore.sh.
# That the hook and /usage-report read a remote the same way is tested by
# skills/usage-report/2026-12-06-test-usage-report.sh.

HERE=$(cd "$(dirname "$0")" && pwd -P)
HOOK="$HERE/2026-12-06-session-register.sh"
JQ=/usr/bin/jq
[ -x "$JQ" ] || JQ=$(command -v jq) || { echo "WRONG | jq is needed for this test"; exit 1; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-register-test.XXXXXX") || exit 1
cleanup() { chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}

export ZEROE_AGENTIC_DIR="$TMP/zeroe"
export CLAUDE_CODE_ENTRYPOINT=cli
export CLAUDE_PID=$$
unset ORCA_TERMINAL_HANDLE ORCA_WORKTREE_ID
REG="$ZEROE_AGENTIC_DIR/sessions.jsonl"
ERRLOG="$ZEROE_AGENTIC_DIR/register-errors.log"
lastis() { tail -n 1 "$REG" | "$JQ" -e "$1"; }
newgit() {  # newgit <folder> [branch]: an empty repo on that branch, no commits, no network
  mkdir -p "$1" && git -C "$1" init -q && git -C "$1" symbolic-ref HEAD "refs/heads/${2:-main}"
}
ev() {  # ev <event> <session id> <cwd>: the JSON Claude Code gives the hook
  "$JQ" -cn --arg e "$1" --arg s "$2" --arg c "$3" \
    '{hook_event_name: $e, session_id: $s, cwd: $c, transcript_path: "/x/t.jsonl"}
     + (if $e == "SessionEnd" then {reason: "other"} else {source: "startup"} end)'
}

# ---- a project repo with a remote, a Client line and a Ledger branch
A="$TMP/work/sample app"
newgit "$A" session-03-ex5-sample-task
git -C "$A" remote add origin git@github.com:Example-Org/Sample-App.git
printf '# Project\n\n- **Project name:** Sample\n- **Client:** Example Client Ltd\n' > "$A/CLAUDE.md"
mkdir -p "$A/src"

t0=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
ev SessionStart s-a "$A/src" | "$HOOK"; rc=$?
t1=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
check "start: exits 0" test "$rc" = 0
check "start: project, client and branch are on the start line too" lastis '.event == "start" and .project == "example-org/sample-app" and .client == "Example Client Ltd" and .branch == "session-03-ex5-sample-task"'
check "start: no machine or model fields (those stay on the end line)" lastis '(has("machine") | not) and (has("model") | not)'
check "start: still has what restore-sessions reads" lastis '.v == 1 and .session_id == "s-a" and .source == "startup" and (.flags | type == "object")'
check "start: quick" perl -e "exit(($t1 - $t0) < 1.0 ? 0 : 1)"

t0=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
ev SessionEnd s-a "$A/src" | "$HOOK"; rc=$?
t1=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
check "end: the register uses the Codex three-second maximum" "$JQ" -e \
  '[.hooks.SessionEnd[].hooks[] | select(.command | contains("session-register.sh")) | .timeout] == [3]' "$HERE/hooks.json"
check "end: exits 0" test "$rc" = 0
check "end: project is owner/name from the remote, lower case" lastis '.event == "end" and .project == "example-org/sample-app"'
check "end: client comes from the Client line in CLAUDE.md" lastis '.client == "Example Client Ltd"'
check "end: machine name is recorded" lastis '.machine | type == "string" and length > 0'
check "end: git branch name is recorded" lastis '.branch == "session-03-ex5-sample-task"'
check "end: has a model field (empty when nothing gives one)" lastis 'has("model")'
check "end: the remote address itself is not kept" bash -c "! tail -n 1 '$REG' | grep -q 'git@github.com'"
check "end: still has what restore-sessions reads" lastis '.v == 1 and .session_id == "s-a" and .cwd and (.flags | type == "object")'
check "end: finishes well inside Claude Code's 1.5 s budget" perl -e "exit(($t1 - $t0) < 1.0 ? 0 : 1)"

# ---- model from Claude Code's input
printf '%s' '{"hook_event_name":"SessionEnd","session_id":"s-m","cwd":"/nonexistent","reason":"other","model":{"id":"claude-opus-5-5"}}' | "$HOOK"
check "end: model taken from the hook input when given" lastis '.model == "claude-opus-5-5"'

# ---- a repo with no remote
B="$TMP/work/no-remote"
newgit "$B"
ev SessionEnd s-b "$B" | "$HOOK"; rc=$?
check "no remote: exits 0" test "$rc" = 0
check "no remote: project is empty" lastis '.project == null and .branch == "main"'
check "no CLAUDE.md: client is empty" lastis '.client == null'

# ---- not a repo at all
mkdir -p "$TMP/work/plain"
ev SessionEnd s-c "$TMP/work/plain" | "$HOOK"
check "not a repo: project and branch are empty" lastis '.project == null and .branch == null'

# ---- an https remote with a token in it, and a template placeholder for the client
C="$TMP/work/https"
newgit "$C"
git -C "$C" remote add upstream "https://someone:EXAMPLE_TOKEN_not_a_real_secret@git.example.invalid/acme/widgets.git/"
printf -- '- **Client:** <<CLIENT NAME, or leave empty>>\n' > "$C/CLAUDE.md"
ev SessionEnd s-d "$C" | "$HOOK"
check "https remote (not origin): owner/name still found" lastis '.project == "acme/widgets"'
check "a token in the remote is never written" bash -c "! grep -q EXAMPLE_TOKEN '$REG'"
check "a <<placeholder>> Client line counts as empty" lastis '.client == null'

# ---- a plain "Client:" line
printf 'Client: Example Two\n' > "$B/CLAUDE.md"
ev SessionEnd s-e "$B" | "$HOOK"
check "a plain Client: line is read too" lastis '.client == "Example Two"'

# ---- remotes: trailing slashes, and a local path gives no project
D="$TMP/work/slashes"
newgit "$D"
git -C "$D" config remote.origin.url "https://git.example.invalid/acme/widgets.git//"
ev SessionEnd s-h "$D" | "$HOOK"
check "remote with trailing slashes after .git: owner/name found" lastis '.project == "acme/widgets"'
git -C "$D" config remote.origin.url "/Users/someone/repos/web"
ev SessionEnd s-i "$D" | "$HOOK"
check "a local-path remote gives no project, not a made-up one" lastis '.session_id == "s-i" and .project == null'
git -C "$D" config remote.origin.url "../web"
ev SessionStart s-j "$D" | "$HOOK"
check "a relative local-path remote gives no project" lastis '.session_id == "s-j" and .project == null'

# ---- CLAUDE.md: a symlink is skipped, only the first 64 KB are read, a FIFO never blocks
E="$TMP/work/linked"
newgit "$E"
printf 'Client: Linked Client\n' > "$TMP/elsewhere.md"
ln -s "$TMP/elsewhere.md" "$E/CLAUDE.md"
ev SessionEnd s-k "$E" | "$HOOK"; rc=$?
check "a symlinked CLAUDE.md is skipped" lastis '.session_id == "s-k" and .client == null'
check "a symlinked CLAUDE.md: exits 0" test "$rc" = 0
F="$TMP/work/long"
newgit "$F"
{ head -c 70000 /dev/zero | tr '\0' 'x'; printf '\nClient: Too Late\n'; } > "$F/CLAUDE.md"
ev SessionEnd s-l "$F" | "$HOOK"
check "a Client line past the first 64 KB is not read" lastis '.session_id == "s-l" and .client == null'
{ head -c 60000 /dev/zero | tr '\0' 'x'; printf '\nClient: In Time\n'; } > "$F/CLAUDE.md"
ev SessionEnd s-m2 "$F" | "$HOOK"
check "a Client line inside the first 64 KB is read" lastis '.session_id == "s-m2" and .client == "In Time"'
G="$TMP/work/fifo"
newgit "$G"
mkfifo "$G/CLAUDE.md"
t0=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
ev SessionEnd s-n "$G" | "$HOOK"; rc=$?
t1=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
check "a CLAUDE.md that is a pipe never blocks the session" bash -c "[ $rc = 0 ] && perl -e 'exit(($t1 - $t0) < 1.0 ? 0 : 1)'"

# ---- failures never block
before=$(wc -l < "$REG")
printf 'not json at all' | "$HOOK"; rc=$?
check "bad input: exits 0" test "$rc" = 0
check "bad input: writes no line" test "$(wc -l < "$REG")" = "$before"
check "bad input: the failure is logged" grep -q "could not build the register line" "$ERRLOG"

# On macOS /bin holds no git. On Linux /bin is often a link to /usr/bin, which does: there the
# hook gets a folder of links to everything in /bin except git.
NOGIT_PATH=/usr/bin/false-only:/bin
if [ -x /bin/git ]; then
  mkdir -p "$TMP/nogit-bin"
  for f in /bin/*; do [ "${f##*/}" = git ] || ln -s "$f" "$TMP/nogit-bin/"; done
  NOGIT_PATH="$TMP/nogit-bin"
fi
ev SessionEnd s-f "$A" | env PATH="$NOGIT_PATH" "$HOOK" 2>/dev/null; rc=$?
check "git not found: exits 0" test "$rc" = 0
check "git not found: the line is still written, project empty" lastis '.session_id == "s-f" and .project == null'

RO="$TMP/readonly"
mkdir -p "$RO" && chmod 500 "$RO"
t0=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
ev SessionEnd s-g "$A" | ZEROE_AGENTIC_DIR="$RO" "$HOOK" 2>"$TMP/ro-stderr"; rc=$?
t1=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
check "register folder not writable: exits 0" test "$rc" = 0
check "register folder not writable: says nothing on screen" test ! -s "$TMP/ro-stderr"
check "register folder not writable: returns at once" perl -e "exit(($t1 - $t0) < 1.0 ? 0 : 1)"

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$fails check(s) wrong."; exit 1
