#!/bin/bash
# Test for the usage script (decision 53's bands): read, decide-start and decide-running, with
# stand-in answers of `orca account list --json` for each band.
# Prints one line per check:  OK|WRONG | check.  Exits 1 if any check is wrong.
#
#   skills/coordinate/2026-12-08-test-usage.sh
#
# Everything happens in one mktemp folder, deleted at the end: stand-in usage JSON, a made-up
# ZEROE_AGENTIC_DIR with a run folder for the Codex control file, and a stand-in orca first on
# PATH. No real Orca, no network, no model call. Runs on macOS and on ubuntu-latest.

HERE=$(cd "$(dirname "$0")" && pwd -P)
USAGE="$HERE/2026-12-08-usage.py"
RUN=run_usage01

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-usage-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)
unset CODEX_HOME
export ZEROE_AGENTIC_DIR="$TMP/state"
RD="$ZEROE_AGENTIC_DIR/coordinator/$RUN"
mkdir -p "$RD" "$TMP/bin" "$TMP/j"
# The run's state: no workers yet, max_workers 3. decide-start --run reads it for the pace cap,
# and holds a worker when it cannot be read (fails closed).
EMPTY_STATE='{"settings": {"max_workers": 3}, "prs": {}, "workers": {}}'
printf '%s\n' "$EMPTY_STATE" > "$RD/state.json"
# The personal layer (KIT-27, decision 69): a stand-in for the owner's profile, with the run's current
# settings (home start 95, reserve USD 25, pace from 60, three workers). Every case written before
# KIT-27 runs with it and passes unchanged. "The personal layer" below runs with no profile and
# with bad ones, in a folder of its own. The test never reads the real ~/.zeroe-agentic.
OWNER_PROFILE='{"owner": {"name": "Stand-in owner", "githubRepoForLiveTests": "example-org/example-repo"}, "accounts": [{"name": "home", "role": "home"}, {"name": "worker", "role": "worker", "orcaProfileHome": "/tmp/example-orca-home"}], "limits": {"homeStart": 95, "workerStart": 85, "paceFrom": 60, "maxWorkers": 3}, "credits": {"reserveUsd": 25}, "design": {"skill": "super-designer"}}'
printf '%s\n' "$OWNER_PROFILE" > "$ZEROE_AGENTIC_DIR/profile.json"

fails=0
passed=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then
    echo "OK    | $name"; passed=$((passed + 1))
  else
    echo "WRONG | $name"; fails=$((fails + 1))
  fi
}
is() { [ "$1" = "$2" ]; }
has() { grep -qF -- "$2" "$1"; }

# The stand-in orca: `account list --json` answers from $TMP/orca-answer.json, or fails when
# $TMP/orca-fails is there. Anything else fails.
cat > "$TMP/bin/orca" <<'__ORCA__'
#!/bin/bash
D=$(cd "$(dirname "$0")/.." && pwd -P)
if [ "$1 $2" = "terminal create" ]; then   # the per-session start (decision 58 part 3): logged apart
  for a in "$@"; do printf '%s\n' "$a"; done > "$D/terminal-create.args"
  [ -f "$D/create-fails" ] && { echo "terminal_create_failed: no such worktree" >&2; exit 1; }
  printf '{"ok": true, "result": {"terminal": {"handle": "term_standin"}}}\n'
  exit 0
fi
if [ "$1" = terminal ]; then   # read-screen's wait, send, read and close: logged apart
  printf 'orca %s\n' "$*" >> "$D/terminal.log"
  if [ "$2" = read ]; then cat "$D/screen-answer.json" 2>/dev/null || exit 1; fi
  exit 0
fi
printf 'orca %s\n' "$*" >> "$D/orca.log"
[ "$1 $2" = "account list" ] || { echo "stand-in orca: not handled: $*" >&2; exit 1; }
[ -f "$D/orca-fails" ] && { echo "runtime_unavailable: Orca is not running" >&2; exit 1; }
cat "$D/orca-answer.json"
__ORCA__
chmod +x "$TMP/bin/orca"
export PATH="$TMP/bin:$PATH"

RESET_S=1765200000000          # the planted session reset: 2025-12-08T13:20:00Z
RESET_W=1765500000000          # the planted weekly reset:  2025-12-12T00:40:00Z
RESET_S_ISO=2025-12-08T13:20:00Z
RESET_W_ISO=2025-12-12T00:40:00Z
OFF='{"enabled": false, "spent": 0, "spendLimit": 0}'
ROOM='{"enabled": true, "spent": 10, "spendLimit": 100}'        # 90 of room: credits usable (decision 63)
NEAR='{"enabled": true, "spent": 80, "spendLimit": 100}'        # 20 of room: within the USD 25 reserve
USEDUP='{"enabled": true, "spent": 100, "spendLimit": 100}'
ZERO='{"enabled": true, "spent": 0, "spendLimit": 0}'

# mk <name> <claude session> <claude weekly> <claude extraUsage> <codex session> <codex weekly>
mk() {
  printf '{"ok": true, "result": {"rateLimits": {"claude": {"session": {"usedPercent": %s, "resetsAt": %s}, "weekly": {"usedPercent": %s, "resetsAt": %s}, "extraUsage": %s}, "codex": {"session": {"usedPercent": %s, "resetsAt": null}, "weekly": {"usedPercent": %s, "resetsAt": null}, "extraUsage": null}}}}\n' \
    "$2" "$RESET_S" "$3" "$RESET_W" "$4" "$5" "$6" > "$TMP/j/$1.json"
}
u() { python3 -I "$USAGE" "$@"; }
field() {  # field <json file> <dotted key>: prints the value ("null" for none)
  python3 -I -c '
import json, sys
v = json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    v = (v[int(k)] if int(k) < len(v) else None) if isinstance(v, list) else (v or {}).get(k)
print("null" if v is None else (json.dumps(v) if isinstance(v, (dict, list, bool)) else v))' "$1" "$2"
}
# start <case> <kind> <files> [--run RUN]: runs decide-start, keeps out/err/rc
start() { local c=$1 k=$2 f=$3; shift 3; u decide-start --kind "$k" --files "$f" --from "$TMP/j/$c.json" "$@" > "$TMP/o.json" 2> "$TMP/e.txt"; echo $? > "$TMP/rc"; }
running() { local c=$1 f=$2; shift 2; u decide-running --files "$f" --from "$TMP/j/$c.json" "$@" > "$TMP/o.json" 2> "$TMP/e.txt"; echo $? > "$TMP/rc"; }
act() { field "$TMP/o.json" action; }
rc() { cat "$TMP/rc"; }

APP="src/app.ts, docs/guide.md (new)"
RULES="skills/coordinate/SKILL.md, docs/guide.md"

export ZEROE_CODEX_RUNTIMES="$TMP/runtimes"
PROOF_BIN="$ZEROE_CODEX_RUNTIMES/0.174.0/bin/codex"
mkdir -p "${PROOF_BIN%/*}"
printf '#!/bin/sh\nexit 1\n' > "$PROOF_BIN"
chmod +x "$PROOF_BIN"
prove() {
  printf '{"proved":true,"codex_binary":"%s","codex_version":"codex-cli %s"}\n' \
    "${1:-$PROOF_BIN}" "${2:-0.174.0}" > "$RD/codex-control.json"
}
unprove() { rm -f "$RD/codex-control.json"; }

# ================================================================ read

mk c50 50 20 "$OFF" 10 10
u read --from "$TMP/j/c50.json" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "read: exit 0 on a good reading" is "$r" 0
check "read: Claude's figure is 50" is "$(field "$TMP/o.json" claude.figure)" 50.0
check "read: Claude's band is normal" is "$(field "$TMP/o.json" claude.band)" normal
check "read: Codex's figure is 10" is "$(field "$TMP/o.json" codex.figure)" 10.0
check "read: the soonest reset is the planted session reset" is "$(field "$TMP/o.json" soonest_reset)" "$RESET_S_ISO"
check "read: Claude's extra usage is off" is "$(field "$TMP/o.json" extra_usage.claude.state)" off
check "read: no Codex control without a run" is "$(field "$TMP/o.json" codex_control.proved)" false
check "read: extra usage off raises no needs-you item" is "$(field "$TMP/o.json" needs_you)" "[]"
check "read: prints nothing on stderr" test ! -s "$TMP/e.txt"
check "read: gives a line for the round log" has "$TMP/o.json" "Claude 50% (normal"

# The same through the stand-in orca, with no --from.
cp "$TMP/j/c50.json" "$TMP/orca-answer.json"
u read > "$TMP/o.json" 2>/dev/null; r=$?
check "read: asks orca account list --json when no file is given" sh -c "[ $r = 0 ] && grep -qx 'orca account list --json' '$TMP/orca.log'"

# ================================================================ Claude's bands

# 50%: everything starts on Claude, and a running worker goes on.
start c50 worker "$APP"
check "50%: a worker starts on Claude" sh -c "[ '$(act)' = start-claude ] && [ $(rc) = 0 ]"
start c50 worker "$RULES"
check "50%: a rules-task worker starts on Claude" is "$(act)" start-claude
start c50 review "$APP"
check "50%: a review starts on Claude" is "$(act)" start-claude
running c50 "$APP"
check "50%: a running worker goes on" is "$(act)" go-on

# 86%: no new Claude workers or reviews; without the Codex control nothing goes to Codex.
mk c86 86 40 "$OFF" 10 10
start c86 worker "$APP"
check "86%: an app-code worker holds (exit 4)" sh -c "[ '$(act)' = hold ] && [ $(rc) = 4 ]"
check "86%: the hold says the Codex control is not proved" has "$TMP/o.json" "not proved"
check "86%: the hold gives a one-line reason on stderr" sh -c "[ \$(wc -l < '$TMP/e.txt') = 1 ] && grep -q 'hold' '$TMP/e.txt'"
start c86 review "$APP"
check "86%: a review holds" is "$(act)" hold
running c86 "$APP"
check "86%: a running worker goes on" is "$(act)" go-on
u read --from "$TMP/j/c86.json" > "$TMP/o.json"
check "86%: Claude's band is no-new-starts" is "$(field "$TMP/o.json" claude.band)" no-new-starts

# 96%: reviews wait; a running worker that cannot hand over goes on until 100%.
mk c96 96 40 "$OFF" 10 10
start c96 worker "$APP"
check "96%: a worker holds" is "$(act)" hold
start c96 review "$APP"
check "96%: a review holds" is "$(act)" hold
running c96 "$APP"
check "96%: with no Codex control a running worker goes on" is "$(act)" go-on
u read --from "$TMP/j/c96.json" > "$TMP/o.json"
check "96%: Claude's band is handover" is "$(field "$TMP/o.json" claude.band)" handover

# 100%, extra usage off: nothing starts, a running worker waits in place.
mk c100 100 40 "$OFF" 10 10
start c100 worker "$APP"
check "100%: a worker holds" is "$(act)" hold
check "100%: the hold says no new tasks" has "$TMP/o.json" "no new tasks"
start c100 review "$APP"
check "100%: a review holds" is "$(act)" hold
running c100 "$APP"
check "100%, extra usage off: a running worker waits in place" is "$(act)" wait-in-place
check "100%, waiting in place: no restart time" is "$(field "$TMP/o.json" restart_after)" null
u read --from "$TMP/j/c100.json" > "$TMP/o.json"
check "100%: Claude's band is full" is "$(field "$TMP/o.json" claude.band)" full

# The band is set by the weekly figure when it is higher.
mk wk 10 90 "$OFF" 10 10
u read --from "$TMP/j/wk.json" > "$TMP/o.json"
check "weekly higher: Claude's figure is the weekly 90" is "$(field "$TMP/o.json" claude.figure)" 90.0
check "weekly higher: the band is no-new-starts" is "$(field "$TMP/o.json" claude.band)" no-new-starts
start wk worker "$APP"
check "weekly higher: a worker holds" is "$(act)" hold
mk wk100 30 100 "$ROOM" 10 10
running wk100 "$APP"
check "weekly at 100%, extra room above the reserve: goes on, on credits (decision 63; was worker-stop)" is "$(act)" go-on
mk wk100n 30 100 "$NEAR" 10 10
running wk100n "$APP"
check "weekly at 100%, credits within the reserve: worker-stop" is "$(act)" worker-stop
check "weekly at 100%: the restart is after the weekly reset, not the session one" is "$(field "$TMP/o.json" restart_after)" "$RESET_W_ISO"

# ================================================================ Codex reaching 100% first

mk cx 90 40 "$OFF" 100 60
start cx worker "$APP" --run "$RUN"
check "Codex at 100% first, control not proved: Claude's 85% band still holds a worker (decision 32, 8 Dec)" is "$(act)" hold
start cx review "$APP" --run "$RUN"
check "Codex at 100% first, control not proved: a review holds" is "$(act)" hold
prove
start cx worker "$APP" --run "$RUN"
check "Codex at 100% first, control proved: back to Claude, a worker starts there" is "$(act)" start-claude
start cx worker "$RULES" --run "$RUN"
check "Codex at 100% first, control proved: a rules task starts on Claude too" is "$(act)" start-claude
start cx review "$APP" --run "$RUN"
check "Codex at 100% first, control proved: a review starts on Claude (decision 32, 8 Dec)" is "$(act)" start-claude
mk cx97 97 40 "$OFF" 100 60
running cx97 "$APP" --run "$RUN"
check "Codex at 100% first, Claude at 97%: a running worker goes on" is "$(act)" go-on
start cx97 review "$APP" --run "$RUN"
check "Codex at 100% first, Claude at 97%: a review still starts, up to 100%" is "$(act)" start-claude
mk cx100 100 40 "$OFF" 100 60
start cx100 worker "$APP" --run "$RUN"
check "Codex and Claude both at 100%: nothing starts" is "$(act)" hold
running cx100 "$APP" --run "$RUN"
check "Codex and Claude both at 100%, extra off: a running worker waits in place" is "$(act)" wait-in-place
unprove

# ================================================================ extra usage on, with room left

mk room100 100 40 "$ROOM" 10 10
u read --from "$TMP/j/room100.json" > "$TMP/o.json"
check "extra room: counted as credits that could be spent" is "$(field "$TMP/o.json" extra_usage.claude.could_spend)" true
check "extra room: one needs-you item" is "$(field "$TMP/o.json" needs_you.0.kind)" owner-step
check "extra room: its id is stable for the day" is "$(field "$TMP/o.json" needs_you.0.id)" "usage:claude-extra-usage:$(date -u +%F)"
check "extra room: only one item" is "$(field "$TMP/o.json" needs_you.1)" null
prove
running room100 "$RULES" --run "$RUN"
check "extra room, control proved: a rules-task worker hands over to Codex like any other (decision 113; was go-on)" is "$(act)" hand-over-codex
check "extra room: the rules task is named" is "$(field "$TMP/o.json" rules_task)" true
running room100 "$APP" --run "$RUN"
check "extra room, control proved: an app-code worker hands over to Codex" is "$(act)" hand-over-codex
mk room96 96 40 "$ROOM" 10 10
running room96 "$RULES" --run "$RUN"
check "extra room at 96%, control proved: a rules-task worker hands over to Codex (decision 113; was go-on)" is "$(act)" hand-over-codex
unprove

# ================================================================ no Codex control, app-code worker at 100%

running c100 "$APP" --run "$RUN"
check "no control, extra off: the app-code worker waits in place" is "$(act)" wait-in-place
mk used100 100 40 "$USEDUP" 10 10
running used100 "$APP" --run "$RUN"
check "no control, extra used up (spent = limit): waits in place" is "$(act)" wait-in-place
u read --from "$TMP/j/used100.json" > "$TMP/o.json"
check "extra used up: no needs-you item" is "$(field "$TMP/o.json" needs_you)" "[]"
check "extra used up: settles the day's extra-usage item" has "$TMP/o.json" "usage:claude-extra-usage:"
mk zero100 100 40 "$ZERO" 10 10
running zero100 "$APP" --run "$RUN"
check "no control, extra on with limit 0 and spent 0: blocked, waits in place" is "$(act)" wait-in-place
running room100 "$APP" --run "$RUN"
check "no control, extra on with room above the reserve: goes on, on credits (decision 63; was worker-stop)" is "$(act)" go-on
mk near100 100 40 "$NEAR" 10 10
running near100 "$APP" --run "$RUN"
check "no control, extra on within the reserve: worker-stop" is "$(act)" worker-stop
check "worker-stop: a resume note and --retry-of are named" sh -c "grep -q 'resume note' '$TMP/o.json' && grep -q -- '--retry-of' '$TMP/o.json'"
check "worker-stop: the restart is after the planted reset" is "$(field "$TMP/o.json" restart_after)" "$RESET_S_ISO"
check "worker-stop: says the Codex control is not proved" has "$TMP/o.json" "not proved"
mk nullx 100 40 null 10 10
running nullx "$APP"
check "no control, extra usage that cannot be read: worker-stop" is "$(act)" worker-stop
u read --from "$TMP/j/nullx.json" > "$TMP/o.json"
check "extra usage that cannot be read: one needs-you item" is "$(field "$TMP/o.json" needs_you.0.kind)" owner-step

# ================================================================ the Codex control proved

prove "$PROOF_BIN" 0.173.0
start c86 worker "$APP" --run "$RUN"
check "a proof for a different version cannot route a worker" is "$(act)" hold
prove "$TMP/bin/codex"
start c86 worker "$APP" --run "$RUN"
check "the same version at a different path has no proof" is "$(act)" hold
prove
start c86 worker "$APP" --run "$RUN"
check "control proved, 86%: an app-code task goes to Codex" sh -c "[ '$(act)' = start-codex ] && [ $(rc) = 0 ]"
start c86 worker "$RULES" --run "$RUN"
check "control proved, 86%: a rules task goes to Codex too (decision 113; was hold)" is "$(act)" start-codex
check "control proved, 86%: the answer still names the rules file" has "$TMP/o.json" "skills/coordinate/SKILL.md"
start c86 worker "hooks/2026-12-06-guard-hard-rules.sh" --run "$RUN"
check "control proved, 86%: a change to the guard hook gets start-codex (decision 113)" is "$(act)" start-codex
check "control proved, 86%: and is still a rules task (high effort, decision 56)" is "$(field "$TMP/o.json" rules_task)" true
start c86 review "$APP" --run "$RUN"
check "control proved, 86%: a review waits for Claude's band" is "$(act)" hold
start c100 worker "$APP" --run "$RUN"
check "control proved, Claude at 100%: an app-code task goes to Codex" is "$(act)" start-codex
running c96 "$APP" --run "$RUN"
check "control proved, 96%: a running app-code worker hands over to Codex" is "$(act)" hand-over-codex
running c96 "$RULES" --run "$RUN"
check "control proved, 96%: a running rules-task worker hands over to Codex too (decision 113; was go-on)" is "$(act)" hand-over-codex
running c100 "$RULES" --run "$RUN"
check "control proved, 100%, extra off: a rules-task worker hands over to Codex (decision 113; was wait-in-place)" is "$(act)" hand-over-codex
start c86 worker "$APP"
check "control proved but no --run: not proved, holds" is "$(act)" hold
printf '{"proved": false}\n' > "$RD/codex-control.json"
start c86 worker "$APP" --run "$RUN"
check "a control file that does not say proved: holds" is "$(act)" hold
printf 'not json' > "$RD/codex-control.json"
start c86 worker "$APP" --run "$RUN"
check "a control file that cannot be read: holds" is "$(act)" hold
rm -f "$RD/codex-control.json"
printf '{"proved": true}\n' > "$TMP/elsewhere.json"
ln -s "$TMP/elsewhere.json" "$RD/codex-control.json"
start c86 worker "$APP" --run "$RUN"
check "a control file that is a link: not proved" is "$(act)" hold
rm -f "$RD/codex-control.json"
mk cxnone 86 40 "$OFF" 10 10
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); d["result"]["rateLimits"]["codex"]=None; json.dump(d, open(sys.argv[1],"w"))' "$TMP/j/cxnone.json"
prove
start cxnone worker "$APP" --run "$RUN"
check "control proved but no Codex reading: holds" is "$(act)" hold
unprove

# ================================================================ the rules files

prove
rules_case() {  # rules_case <expected true|false> <files>
  start c50 worker "$2" --run "$RUN"
  check "rules file list [$2] is a rules task: $1" is "$(field "$TMP/o.json" rules_task)" "$1"
}
for f in CLAUDE.md AGENTS.md docs/sub/claude.md hooks/pre-push .claude/settings.json .claude-plugin/plugin.json \
         .github/workflows/checks.yml .GitHub/Workflows/x.yml bots/2026-12-06-worker-rules.md \
         agents/security-reviewer.md skills/coordinate/ agents/reuse-reviewer.md agents/qa-reviewer.md \
         skills/coordinate/2026-12-08-usage.py "skills/coordinate/new.py (new)" skills/ agents/ bots/ ./ . \
         ../outside.md /etc/passwd "~/x" "src/app.ts, hooks/x.sh" hooks skills agents bots .github \
         skills/coordinate skills/watch-workers/SKILL.md skills/handoff/SKILL.md Skills/Handoff/skill.md; do
  rules_case true "$f"
done
for f in src/app.ts docs/guide.md skills/needs-you/2026-12-06-needs-you.py agents/notes.md "docs/, src/" \
         bots/other.md .githubish/x.md skills/needs-you docs; do
  rules_case false "$f"
done
start c50 worker ""
check "an empty file list counts as a rules task" is "$(field "$TMP/o.json" rules_task)" true
unprove

# ================================================================ a failed or empty read

failed_case() {  # failed_case <name>: the last decide-start and decide-running outputs
  check "$1: decide-start exits 3" is "$(rc)" 3
  check "$1: nothing starts" is "$(act)" hold
  check "$1: one needs-you item" sh -c "[ '$(field "$TMP/o.json" needs_you.0.kind)' = failure ] && [ '$(field "$TMP/o.json" needs_you.1)' = null ]"
  check "$1: its id is stable for the day" is "$(field "$TMP/o.json" needs_you.0.id)" "usage:read-failed:$(date -u +%F)"
  check "$1: a one-line reason on stderr" sh -c "[ \$(wc -l < '$TMP/e.txt') = 1 ]"
}
touch "$TMP/orca-fails"
u decide-start --kind worker --files "$APP" > "$TMP/o.json" 2> "$TMP/e.txt"; echo $? > "$TMP/rc"
failed_case "orca fails"
u decide-start --kind review --files "$APP" > "$TMP/o.json" 2> "$TMP/e.txt"; echo $? > "$TMP/rc"
check "orca fails: a review does not start either" sh -c "[ '$(act)' = hold ] && [ $(rc) = 3 ]"
u read > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "orca fails: read exits 3" is "$r" 3
check "orca fails: Orca's own error text stays out of the needs-you title" sh -c "! grep -q 'runtime_unavailable' '$TMP/o.json' && grep -q 'runtime_unavailable' '$TMP/e.txt'"
u decide-running --files "$APP" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "orca fails: decide-running exits 3 and changes nothing (go-on)" sh -c "[ $r = 3 ] && [ '$(act)' = go-on ]"
rm -f "$TMP/orca-fails"

echo '{"ok": true, "result": {"rateLimits": {"claude": null, "codex": null}}}' > "$TMP/j/empty.json"
start empty worker "$APP"
failed_case "empty read (no Claude usage)"
echo '{"ok": true, "result": {"rateLimits": {"claude": {"session": {"usedPercent": null}, "weekly": {}}}}}' > "$TMP/j/nopct.json"
start nopct worker "$APP"
failed_case "empty read (no usedPercent)"
echo '{"ok": true, "result": {}}' > "$TMP/j/norl.json"
start norl worker "$APP"
failed_case "empty read (no rateLimits)"
printf 'not json at all' > "$TMP/j/bad.json"
start bad worker "$APP"
failed_case "an answer that is not JSON"
u decide-start --kind worker --files "$APP" --from "$TMP/j/missing.json" > "$TMP/o.json" 2> "$TMP/e.txt"; echo $? > "$TMP/rc"
failed_case "a stand-in file that is not there"
check "a usedPercent of true is no usage" sh -c "echo '{\"result\":{\"rateLimits\":{\"claude\":{\"session\":{\"usedPercent\":true}}}}}' > '$TMP/j/bool.json'; python3 -I '$USAGE' read --from '$TMP/j/bool.json' >/dev/null 2>&1; [ \$? = 3 ]"

# ================================================================ the real reading of 8 Dec 2026

cat > "$TMP/j/real.json" <<'__JSON__'
{"ok": true, "result": {"rateLimits": {
  "claude": {"session": {"usedPercent": 32, "resetsAt": 1765200000000}, "weekly": {"usedPercent": 100, "resetsAt": 1765500000000},
             "extraUsage": {"enabled": true, "spent": 334.3, "spendLimit": 400}},
  "codex": {"session": {"usedPercent": 0}, "weekly": {"usedPercent": 3}, "extraUsage": null}}}}
__JSON__
u read --from "$TMP/j/real.json" > "$TMP/o.json"
check "real reading: credits could be spent" sh -c "[ '$(field "$TMP/o.json" extra_usage.claude.state)' = room ] && [ '$(field "$TMP/o.json" extra_usage.claude.could_spend)' = true ]"
check "real reading: Claude's figure is the weekly 100" is "$(field "$TMP/o.json" claude.figure)" 100.0
check "real reading: Codex at 3%" is "$(field "$TMP/o.json" codex.figure)" 3.0
check "real reading: Codex's extra usage null is unknown" is "$(field "$TMP/o.json" extra_usage.codex.state)" unknown
check "real reading: one needs-you item for the credits" sh -c "grep -q 'spent 334.3 of 400' '$TMP/o.json'"
running real "$APP" --run "$RUN"
check "real reading: an app-code worker goes on, on credits (decision 63; was worker-stop)" is "$(act)" go-on
check "real reading: no restart time while it goes on (decision 63; was the weekly reset)" is "$(field "$TMP/o.json" restart_after)" null
start real worker "$APP" --run "$RUN"
check "real reading: a worker starts on Claude, on credits (decision 63; was hold)" is "$(act)" start-claude

# ================================================================ credits (decision 63)

today=$(date -u +%F)
CR_ROOM='{"enabled": true, "spent": 347.35, "spendLimit": 400}'
CR_NEAR='{"enabled": true, "spent": 380, "spendLimit": 400}'

# Claude weekly 100%, spent 347.35 of 400: room above the USD 25 reserve.
mk cr_room 30 100 "$CR_ROOM" 10 10
u read --from "$TMP/j/cr_room.json" > "$TMP/o.json"
check "credits 347.35 of 400: read says credits are usable" sh -c "[ '$(field "$TMP/o.json" extra_usage.claude.credits_usable)' = true ] && [ '$(field "$TMP/o.json" credits.claude.usable)' = true ]"
check "credits 347.35 of 400: read names the USD 25 reserve" is "$(field "$TMP/o.json" credits.claude.reserve)" 25
check "credits 347.35 of 400: the round line says credits usable" has "$TMP/o.json" "credits usable"
check "credits 347.35 of 400: one non-blocking item says credits are in use, with spent and limit" sh -c "[ '$(field "$TMP/o.json" needs_you.0.id)' = 'usage:claude-extra-usage:$today' ] && [ '$(field "$TMP/o.json" needs_you.0.blocking)' = false ] && grep -q 'goes on credits: spent 347.35 of 400' '$TMP/o.json' && [ '$(field "$TMP/o.json" needs_you.1)' = null ]"
check "credits 347.35 of 400: the reserve item is settled" has "$TMP/o.json" "usage:claude-credits-reserve:$today"
start cr_room worker "$APP"
check "credits 347.35 of 400: a worker start goes on Claude" sh -c "[ '$(act)' = start-claude ] && [ $(rc) = 0 ] && grep -q 'credits usable' '$TMP/o.json'"
start cr_room worker "$RULES"
check "credits 347.35 of 400: a rules-task worker starts on Claude" is "$(act)" start-claude
start cr_room review "$APP"
check "credits 347.35 of 400: a review starts on Claude" is "$(act)" start-claude
running cr_room "$APP"
check "credits 347.35 of 400: a running worker goes on" is "$(act)" go-on
prove
start cr_room worker "$APP" --run "$RUN"
check "credits 347.35 of 400, control proved: an app-code task still goes to Codex first (a free plan before credits)" is "$(act)" start-codex
unprove
mk cr_room90 90 40 "$CR_ROOM" 10 10
start cr_room90 worker "$APP"
check "credits usable, Claude at 90%: a worker starts on Claude (it has room up to the credit limit)" is "$(act)" start-claude

# Spent 380 of 400: within the reserve on the home account.
mk cr_near 30 100 "$CR_NEAR" 10 10
u read --from "$TMP/j/cr_near.json" > "$TMP/o.json"
check "credits 380 of 400: read says credits are not usable" is "$(field "$TMP/o.json" extra_usage.claude.credits_usable)" false
check "credits 380 of 400: read says within the reserve" is "$(field "$TMP/o.json" extra_usage.claude.within_reserve)" true
check "credits 380 of 400: one blocking item for the reserve" sh -c "[ '$(field "$TMP/o.json" needs_you.0.id)' = 'usage:claude-credits-reserve:$today' ] && [ '$(field "$TMP/o.json" needs_you.0.blocking)' = true ] && grep -q 'spent 380 of 400' '$TMP/o.json' && [ '$(field "$TMP/o.json" needs_you.1)' = null ]"
check "credits 380 of 400: the credits-in-use item is settled" has "$TMP/o.json" "usage:claude-extra-usage:$today"
start cr_near worker "$APP"
check "credits 380 of 400: no worker start (exit 4)" sh -c "[ '$(act)' = hold ] && [ $(rc) = 4 ]"
check "credits 380 of 400: the hold names the reserve" has "$TMP/o.json" "reserve"
start cr_near review "$APP"
check "credits 380 of 400: no review start" is "$(act)" hold
running cr_near "$APP"
check "credits 380 of 400: a running worker on the home account gets worker-stop" is "$(act)" worker-stop
check "credits 380 of 400: with a resume note and --retry-of" sh -c "grep -q 'resume note' '$TMP/o.json' && grep -q -- '--retry-of' '$TMP/o.json'"
check "credits 380 of 400: restarted after the weekly reset" is "$(field "$TMP/o.json" restart_after)" "$RESET_W_ISO"
mk cr_edge 100 40 '{"enabled": true, "spent": 375, "spendLimit": 400}' 10 10
start cr_edge worker "$APP"
check "credits exactly USD 25 below the limit: within the reserve, no start" is "$(act)" hold

# The worker account at 100% with spend limit 0: no credits, waits in place, as before.
mk cr_wacct 100 40 "$ZERO" 10 10
running cr_wacct "$APP"
check "spend limit 0 at 100% (the worker account): waits in place, no credits" is "$(act)" wait-in-place
start cr_wacct worker "$APP"
check "spend limit 0 at 100%: no start" is "$(act)" hold
u read --from "$TMP/j/cr_wacct.json" > "$TMP/o.json"
check "spend limit 0 at 100%: no needs-you item" is "$(field "$TMP/o.json" needs_you)" "[]"

# Codex at 100% with extraUsage null: never credits on Codex.
mk cx_full 50 40 "$OFF" 100 60
prove
start cx_full worker "$APP" --run "$RUN"
check "Codex at 100%, Claude at 50%: the start goes on Claude, not Codex" is "$(act)" start-claude
mk cx_full86 86 40 "$OFF" 100 60
start cx_full86 worker "$APP" --run "$RUN"
check "Codex at 100%: no new Codex start" sh -c "[ '$(act)' != start-codex ]"
u decide-running --agent codex --files "$APP" --from "$TMP/j/cx_full.json" --run "$RUN" > "$TMP/o.json" 2> "$TMP/e.txt"
check "Codex at 100%: a running Codex worker gets worker-stop" is "$(act)" worker-stop
check "Codex at 100%: never waits in place" sh -c "[ '$(act)' != wait-in-place ]"
check "Codex at 100%: the stop names a resume note and --retry-of" sh -c "grep -q 'resume note' '$TMP/o.json' && grep -q -- '--retry-of' '$TMP/o.json'"
check "Codex at 100%: the answer names the agent" is "$(field "$TMP/o.json" agent)" codex
check "Codex at 100%: one needs-you item mentioning the free reset" sh -c "[ '$(field "$TMP/o.json" needs_you.0.id)' = 'usage:codex-limit:$today' ] && [ '$(field "$TMP/o.json" needs_you.0.kind)' = owner-step ] && [ '$(field "$TMP/o.json" needs_you.0.blocking)' = false ] && grep -q 'free usage reset' '$TMP/o.json' && [ '$(field "$TMP/o.json" needs_you.1)' = null ]"
u read --from "$TMP/j/cx_full.json" > "$TMP/o.json"
check "Codex at 100%: read says Codex never uses credits" sh -c "[ '$(field "$TMP/o.json" credits.codex.usable)' = false ] && [ '$(field "$TMP/o.json" extra_usage.codex.credits_usable)' = false ] && grep -q 'never credits' '$TMP/o.json'"
u decide-running --agent codex --files "$APP" --from "$TMP/j/c50.json" --run "$RUN" > "$TMP/o.json"
check "Codex at 10%: a running Codex worker goes on" is "$(act)" go-on
check "Codex below 100%: the Codex-limit item is settled" has "$TMP/o.json" "usage:codex-limit:$today"

# Codex at 96%, past its start limit (95%).
mk cx96 86 40 "$OFF" 96 60
start cx96 worker "$APP" --run "$RUN"
check "Codex at 96%: no new Codex start" sh -c "[ '$(act)' != start-codex ]"
check "Codex at 96%: the reason names Codex's start limit" has "$TMP/o.json" "start limit"
mk cx96h 96 40 "$OFF" 96 60
running cx96h "$APP" --run "$RUN"
check "Codex at 96%: a running Claude worker is not handed over to Codex" sh -c "[ '$(act)' != hand-over-codex ]"
u decide-running --agent codex --files "$APP" --from "$TMP/j/cx96.json" --run "$RUN" > "$TMP/o.json"
check "Codex at 96%: a running Codex worker goes on until 100%" is "$(act)" go-on
mk cx94 86 40 "$OFF" 94 60
start cx94 worker "$APP" --run "$RUN"
check "Codex at 94%, control proved: an app-code task still goes to Codex" is "$(act)" start-codex
unprove

# ================================================================ the Codex hand-off's checks
# codex-refused, codex-secrets, codex-report and codex-paths, on made-up repos outside the state
# folder. Git runs with no global or system config, so the user's own cannot change the answers.
CX="$TMP/cx"
mkdir -p "$CX"
cx_repo() {  # cx_repo <name>: a fresh repo with one commit; prints its path
  local r="$CX/$1"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git init -q -b main "$r" &&
    printf 'ignored/\nnode_modules/\n' > "$r/.gitignore" && printf 'x\n' > "$r/README.md" &&
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$r" add -A &&
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$r" -c user.name=Example -c user.email=example@example.invalid commit -q -m start &&
    printf '%s\n' "$r"
}
cxu() { GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 python3 -I "$USAGE" "$@"; }
plant() {  # plant <repo> <path> [text]
  mkdir -p "$1/$(dirname "$2")" && printf '%s\n' "${3:-x}" > "$1/$2"
}
cx_n=0
refused_case() {  # refused_case <expected rc> <path>
  local r
  # A numbered folder per case: macOS's file system ignores case, so a name from the path would
  # give HOOKS/ and hooks/ the same repo.
  cx_n=$((cx_n + 1))
  r=$(cx_repo "ref-$cx_n") || return 1
  plant "$r" "$2"
  cxu codex-refused "$r" > "$TMP/cx-ref.out" 2>/dev/null
  local rc=$?
  [ "$rc" = "$1" ] || return 1
  [ "$1" = 0 ] || grep -qxF -- "$2" "$TMP/cx-ref.out"
}
# Decision 113: a Codex worker may change every file a Claude worker may, so each path the old
# refused-path check refused now passes (these cases expected exit 1 before session 187).
for p in hooks/pre-push skills/x/SKILL.txt bots/a.md agents/b.md \
         .github/workflows/ci.yml app/.github/x.yml .codex/config.toml src/.codex/x .claude/settings.json \
         .husky/pre-commit .githooks/pre-push CLAUDE.md docs/claude.md AGENTS.md src/agents.md SKILL.md \
         lefthook.yml .lefthook.yaml lefthook-local.yml .pre-commit-config.yaml codex/default.rules \
         .mcp.json app/.envrc .vscode/tasks.json src/.vscode/settings.json .gitmodules \
         .claude-plugin/plugin.json templates/project/hooks/pre-push tools/pre-push; do
  check "codex-refused: $p passes (decision 113)" refused_case 0 "$p"
  up=$(printf '%s' "$p" | tr '[:lower:]' '[:upper:]')
  check "codex-refused: $up (upper case) passes (decision 113)" refused_case 0 "$up"
done
check "codex-refused: a change to the guard hook passes (decision 113)" refused_case 0 hooks/2026-12-06-guard-hard-rules.sh
# A plain file named like an old refused folder passes too (git lists it with no "/").
for p in .claude hooks app/.github .codex; do
  check "codex-refused: a plain file named $p passes (decision 113)" refused_case 0 "$p"
done
link_case() {  # link_case <link path> <target>: a symlink in the change is refused, and named
  local r
  cx_n=$((cx_n + 1))
  r=$(cx_repo "lnk-$cx_n") || return 1
  plant "$r" docs/x/settings.json '{}'
  mkdir -p "$r/$(dirname "$1")" && ln -s "$2" "$r/$1" || return 1
  cxu codex-refused "$r" > "$TMP/cx-ref.out" 2>/dev/null
  [ "$?" = 1 ] && grep -qxF -- "$1" "$TMP/cx-ref.out"
}
check "codex-refused: a .claude symlink to an allowed folder is still refused" link_case .claude docs/x
check "codex-refused: a hooks symlink at the top is still refused" link_case hooks docs/x
check "codex-refused: any other symlink in the change is still refused" link_case src/notes.md ../README.md
check "codex-refused: a plain src/ change passes" refused_case 0 src/app/main.ts
check "codex-refused: a hooks/ folder at any depth passes (decision 113; was refused)" refused_case 0 src/hooks/useThing.ts
check "codex-refused: a file whose name only holds the word hooks passes" refused_case 0 src/usehooks.ts
r=$(cx_repo ignored); plant "$r" node_modules/pkg/.codex/config.toml; ln -s ../README.md "$r/node_modules/pkg/link.md"
cxu codex-refused "$r" > "$TMP/cx-ref.out" 2>/dev/null; rc=$?
check "codex-refused: a symlink in an ignored folder is seen too (exit 1)" is "$rc" 1
check "codex-refused: and only the symlink is named" is "$(cat "$TMP/cx-ref.out")" node_modules/pkg/link.md
r=$(cx_repo hookspath); GIT_CONFIG_GLOBAL=/dev/null git -C "$r" config core.hooksPath tools/git-hooks
plant "$r" tools/git-hooks/pre-commit; plant "$r" tools/other.sh
cxu codex-refused "$r" > "$TMP/cx-ref.out" 2>/dev/null; rc=$?
check "codex-refused: a file in the repo's core.hooksPath folder passes (decision 113; the hand-off runs no workspace hook)" is "$rc" 0
r=$(cx_repo deleted); GIT_CONFIG_GLOBAL=/dev/null git -C "$r" rm -q .gitignore
cxu codex-refused "$r" > /dev/null 2>&1; rc=$?
check "codex-refused: deleting a plain file passes" is "$rc" 0
cxu codex-refused "$CX/no-such-repo" > /dev/null 2>&1; rc=$?
check "codex-refused: a missing workspace fails closed (exit 3)" is "$rc" 3
mkdir -p "$CX/not-a-repo"
cxu codex-refused "$CX/not-a-repo" > /dev/null 2>&1; rc=$?
check "codex-refused: a folder git cannot read fails closed (exit 3)" is "$rc" 3

# codex-secrets: one case per shape, each built in pieces so this file holds no secret shape.
secret_case() {  # secret_case <expected rc> <name> <line>
  local r
  r=$(cx_repo "sec-$2") || return 1
  plant "$r" "src/$2.txt" "$3"
  cxu codex-secrets "$r" > "$TMP/cx-sec.out" 2>/dev/null
  [ "$?" = "$1" ] || return 1
  [ "$1" = 0 ] || { grep -qF "src/$2.txt" "$TMP/cx-sec.out" && ! grep -qF -- "$3" "$TMP/cx-sec.out"; }
}
long=abcdefghijklmnopqrstuvwxyz0123
check "codex-secrets: a private key header is refused, and the line is not printed" secret_case 1 pkey "-----BEGIN RSA ""PRIVATE KEY-----"
check "codex-secrets: a GitHub token is refused" secret_case 1 ghp "token gh""p_$long"
check "codex-secrets: a fine-grained GitHub token is refused" secret_case 1 ghpat "github""_pat_$long"
check "codex-secrets: an OpenAI or Anthropic key is refused" secret_case 1 sk "k = sk-""ant-$long"
check "codex-secrets: an AWS access key id is refused" secret_case 1 aws "id AK""IAABCDEFGHIJKLMNOP"
check "codex-secrets: a Slack token is refused" secret_case 1 slack "xo""xb-1234567890-abc"
check "codex-secrets: a Google API key is refused" secret_case 1 gkey "key AI""za$long$long"
check "codex-secrets: a JSON web token is refused" secret_case 1 jwt "t = ey""J$long.$long"
check "codex-secrets: a bearer token is refused" secret_case 1 bearer "Authorization: Bear""er $long"
check "codex-secrets: the word bearer in prose passes" secret_case 0 bearerword "the bearer of good news"
check "codex-secrets: a quoted password value is refused" secret_case 1 pw "password = \"Hunter""2Hunter2Hunter2\""
check "codex-secrets: an env-file token line is refused" secret_case 1 env "export API_TO""KEN=$long"
check "codex-secrets: an ordinary line passes" secret_case 0 plain "const greeting = \"hello, world\"; // a token of thanks"
check "codex-secrets: a password read from the environment passes" secret_case 0 envread "password = process.env.DB_PASSWORD"
# Fix round 1: unquoted and lower-case values, any case, while references still pass.
check "codex-secrets: an unquoted lower-case password= is refused" secret_case 1 pwlow "pass""word=Hunter2Hunter2Hunter2"
check "codex-secrets: an unquoted lower-case token= is refused" secret_case 1 toklow "tok""en=abcdefghijklmnopqrstuvwxyz"
check "codex-secrets: an unquoted lower-case secret= is refused" secret_case 1 seclow "sec""ret=$long"
check "codex-secrets: a mixed-case Password= is refused" secret_case 1 pwmixed "Pass""word=Hunter2Hunter2Hunter2"
check "codex-secrets: a YAML password: with a long value is refused" secret_case 1 pwyaml "  pass""word: Hunter2Hunter2Hunter2"
check "codex-secrets: a YAML db_password: with a long value is refused" secret_case 1 pwyaml2 "db_pass""word: Hunter2Hunter2Hunter2"
check "codex-secrets: a YAML token: with a long value and a # comment is refused" secret_case 1 tokyamlc "  tok""en: abcdefghijklmnopqr  # db"
check "codex-secrets: an unquoted token = value; in code is refused" secret_case 1 tokcode "const tok""en = $long;"
check "codex-secrets: password=process.env.X with no spaces passes" secret_case 0 envread2 "password=process.env.DB_PASSWORD"
check "codex-secrets: token = response.data.token passes" secret_case 0 tokref "const token = response.data.token;"
check "codex-secrets: token = generateToken() passes" secret_case 0 tokcall "const token = generateToken();"
check "codex-secrets: a YAML password: \${DB_PASSWORD} passes" secret_case 0 pwvar 'password: ${DB_PASSWORD}'
check "codex-secrets: a YAML secret: \${{ secrets.X }} passes" secret_case 0 secvar 'secret: ${{ secrets.DEPLOY_KEY }}'
check "codex-secrets: a short password: value passes" secret_case 0 pwshort "password: changeme"

# codex-report: the doc's two forms, and nothing else.
report_case() {  # report_case <expected rc> <text>
  printf '%b' "$2" > "$TMP/cx-report.txt"
  cxu codex-report "$TMP/cx-report.txt" > "$TMP/cx-report.json" 2>/dev/null
  [ "$?" = "$1" ]
}
check "codex-report: a DONE report -> exit 0" report_case 0 'CODEX WORKER DONE\nChanged: src/a.ts\nsrc/b.ts\nSummary: One. Two. Three.\n'
check "codex-report: its changed files are read" is "$(python3 -I -c 'import json,sys; print(" ".join(json.load(open(sys.argv[1]))["changed"]))' "$TMP/cx-report.json")" "src/a.ts src/b.ts"
check "codex-report: a BLOCKED report -> exit 4" report_case 4 'CODEX WORKER BLOCKED\nQuestion: Which colour?\n'
check "codex-report: free text -> exit 1" report_case 1 'All done, merged it for you.\n'
check "codex-report: a DONE report with no Summary -> exit 1" report_case 1 'CODEX WORKER DONE\nChanged: src/a.ts\n'
check "codex-report: a DONE report naming no file -> exit 1" report_case 1 'CODEX WORKER DONE\nChanged:\nSummary: Nothing.\n'
check "codex-report: two reports in one -> exit 1" report_case 1 'CODEX WORKER DONE\nChanged: a\nSummary: x\nCODEX WORKER DONE\n'
check "codex-report: control characters -> exit 1" report_case 1 'CODEX WORKER DONE\nChanged: a\033[2J\nSummary: x\n'
check "codex-report: a secret shape -> exit 1" report_case 1 "CODEX WORKER DONE\nChanged: a\nSummary: the key is sk-""ant-$long\n"
python3 -I -c 'import sys; open(sys.argv[1], "w").write("CODEX WORKER DONE\nChanged: a\nSummary: " + "x" * 30000 + "\n")' "$TMP/cx-report.txt"
cxu codex-report "$TMP/cx-report.txt" > /dev/null 2>&1; rc=$?
check "codex-report: a report over the limit -> exit 1" is "$rc" 1

# codex-paths: the home in one place, the newest runtime, and nothing made.
for v in 0.9.0 0.20.1 junk; do mkdir -p "$TMP/runtimes/$v/bin"; printf '#!/bin/sh\n' > "$TMP/runtimes/$v/bin/codex"; chmod +x "$TMP/runtimes/$v/bin/codex"; done
mkdir -p "$TMP/runtimes/9.9.9/bin"   # newest number, but no codex in it
printf '#!/bin/sh\ntouch "%s"\necho "codex-cli 9.9.9"\n' "$TMP/path-used" > "$TMP/bin/codex"
chmod +x "$TMP/bin/codex"
u codex-paths > "$TMP/cx-paths.json"
check "codex-paths: picks the newest version with a codex binary" is "$(field "$TMP/cx-paths.json" binary)" "$TMP/runtimes/0.174.0/bin/codex"
check "codex-paths: the workers' Codex home is under the state folder" is "$(field "$TMP/cx-paths.json" home)" "$ZEROE_AGENTIC_DIR/codex-workers-home"
ZEROE_CODEX_RUNTIMES="$TMP/no-runtimes" u codex-paths > "$TMP/cx-paths.json" 2> "$TMP/e.txt"
check "terminal only: the binary stays null" is "$(field "$TMP/cx-paths.json" binary)" null
check "terminal only: explains the proof boundary" has "$TMP/e.txt" "terminal copy on PATH"
prove
ZEROE_CODEX_RUNTIMES="$TMP/no-runtimes" start c86 worker "$APP" --run "$RUN"
check "terminal 9.9.9 cannot inherit Orca's proof" is "$(act)" hold
unprove
check "the terminal copy was never probed" test ! -e "$TMP/path-used"
mkdir -p "$TMP/empty"
ZEROE_CODEX_RUNTIMES="$TMP/no-runtimes" PATH="$TMP/empty" "$(command -v python3)" -I "$USAGE" codex-paths > "$TMP/cx-paths.json" 2> "$TMP/e.txt"
check "neither copy: no binary" is "$(field "$TMP/cx-paths.json" binary)" null
mkdir -p "$TMP/unsafe!/1.0/bin"
cp "$PROOF_BIN" "$TMP/unsafe!/1.0/bin/codex"
ZEROE_CODEX_RUNTIMES="$TMP/unsafe!" u codex-paths > "$TMP/cx-paths.json" 2> "$TMP/e.txt"
check "unsafe Orca path cannot reach a launcher" is "$(field "$TMP/cx-paths.json" binary)" null
ln -s "$TMP/bin/codex" "$TMP/runtimes/9.9.9/bin/codex"
u codex-paths > "$TMP/cx-paths.json" 2> "$TMP/e.txt"
check "a link to a terminal copy cannot impersonate an Orca release" is "$(field "$TMP/cx-paths.json" binary)" null
unset ZEROE_CODEX_RUNTIMES
check "codex-paths: the home is named in one place" is "$(grep -c 'codex-workers-home' "$USAGE")" 1
check "codex-paths: made nothing" test ! -e "$ZEROE_AGENTIC_DIR/codex-workers-home"

# ================================================================ stale readings past a reset (KIT-25)

# mkt <name> <session %> <session resetsAt> <weekly %> <weekly resetsAt> <plan updatedAt>: Claude
# readings with times; Codex low. Times are epoch ms; "null" leaves one out.
mkt() {
  printf '{"ok": true, "result": {"rateLimits": {"claude": {"updatedAt": %s, "session": {"usedPercent": %s, "resetsAt": %s}, "weekly": {"usedPercent": %s, "resetsAt": %s}, "extraUsage": %s}, "codex": {"session": {"usedPercent": 10, "resetsAt": null}, "weekly": {"usedPercent": 10, "resetsAt": null}, "extraUsage": null}}}}\n' \
    "$6" "$2" "$3" "$4" "$5" "$OFF" > "$TMP/j/$1.json"
}
PAST=1765200000000             # 2025-12-08T13:20:00Z: a reset already gone by
BEFORE_PAST=1765190000000      # taken before it
FUT_S=4070908800000            # 2099-01-01T00:00:00Z: a reset still ahead
FUT_S_ISO=2099-01-01T00:00:00Z
FUT_S_NEXT=2099-01-01T00:01:00Z
FUT_W=4071513600000            # 2099-01-08T00:00:00Z
FUT_W_NEXT=2099-01-08T00:01:00Z
BEFORE_FUT=4070900000000       # taken before the future reset

mkt stale 100 "$PAST" 20 "$FUT_W" "$BEFORE_PAST"
start stale worker "$APP"
check "stale: a 100% reading taken before its reset, read after it, starts work" sh -c "[ '$(act)' = start-claude ] && [ $(rc) = 0 ]"
u read --from "$TMP/j/stale.json" > "$TMP/o.json"
check "stale: the session counts as 0%" is "$(field "$TMP/o.json" claude.session)" 0.0
check "stale: the line says stale reading past reset" has "$TMP/o.json" "stale reading past reset"
check "stale: the window is named as stale" is "$(field "$TMP/o.json" claude.stale.0)" session
running stale "$APP"
check "stale: a running worker goes on" is "$(act)" go-on
mkt fresh 100 "$FUT_S" 20 "$FUT_W" "$BEFORE_FUT"
start fresh worker "$APP"
check "not stale: the same 100% reading, now before its reset, holds" sh -c "[ '$(act)' = hold ] && [ $(rc) = 4 ]"
u read --from "$TMP/j/fresh.json" > "$TMP/o.json"
check "not stale: no stale note" sh -c "! grep -q 'stale reading past reset' '$TMP/o.json'"
mkt nostamp 100 "$PAST" 20 "$FUT_W" null
start nostamp worker "$APP"
check "no updatedAt: a reading of unknown age is read as it is, and holds" is "$(act)" hold
mkt after 100 "$PAST" 20 "$FUT_W" "$(( PAST + 1000 ))"
start after worker "$APP"
check "a reading taken after its reset time is read as it is, and holds" is "$(act)" hold
# A window's own updatedAt counts before the plan's.
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); d["result"]["rateLimits"]["claude"]["session"]["updatedAt"]=int(sys.argv[2]); json.dump(d, open(sys.argv[1],"w"))' "$TMP/j/nostamp.json" "$BEFORE_PAST"
start nostamp worker "$APP"
check "stale by the window's own updatedAt: starts work" is "$(act)" start-claude
check "the script names the stale note" sh -c "grep -c 'stale reading past reset' '$USAGE' | grep -qv '^0$'"

# ================================================================ the pace cap (KIT-25)

# pace_case <session %> <running> <expected action>: weekly low, max_workers 3.
pace_case() {
  mkt "pace$1" "$1" "$FUT_S" 20 "$FUT_W" "$BEFORE_FUT"
  start "pace$1" worker "$APP" --running "$2" --max-workers 3
  check "pace: session $1%, $2 running of 3: $3" is "$(act)" "$3"
}
pace_case 40 1 start-claude
pace_case 40 2 start-claude
pace_case 40 3 hold
check "pace: 40% with 3 running says the pace and the cap" has "$TMP/o.json" "pace: 3 running, cap 3 at 40%"
pace_case 60 1 start-claude
pace_case 60 2 hold
check "pace: 60% with 2 running says cap 2" has "$TMP/o.json" "pace: 2 running, cap 2 at 60%"
check "pace: a pace hold exits 4" is "$(rc)" 4
pace_case 60 3 hold
pace_case 85 1 hold
check "pace: at 85% the band holds, as today, not the pace" sh -c "grep -q 'no new Claude workers from 85%' '$TMP/o.json' && ! grep -q '\"reason\": \"pace:' '$TMP/o.json'"
pace_case 85 2 hold
pace_case 85 3 hold
mkt pace60 60 "$FUT_S" 20 "$FUT_W" "$BEFORE_FUT"
start pace60 review "$APP" --running 3 --max-workers 3
check "pace: a review is not capped" is "$(act)" start-claude
start pace60 worker "$APP"
check "pace: with no running count (no run, no --running) the cap is not applied" sh -c "[ '$(act)' = start-claude ] && [ '$(field "$TMP/o.json" pace.applied)' = false ]"
start pace60 worker "$APP" --running 1 --max-workers 1
check "pace: max_workers 1 at 60% keeps its one worker (cap never below 1)" sh -c "[ '$(act)' = hold ] && grep -q 'cap 1 at 60%' '$TMP/o.json'"
start pace60 worker "$APP" --running 0 --max-workers 1
check "pace: max_workers 1 at 60% with none running starts one" is "$(act)" start-claude
# The running count and max_workers from the run's state, max_workers 3. KIT-59: only workers that
# are building count (running, usage-stopped); four done workers whose pull requests are open and
# in review count none, and nor does a released one.
P=https://github.com/Example/app/pull
printf '{"settings": {"max_workers": 3}, "prs": {"%s/1": {"status": "reviewing"}, "%s/2": {"status": "reviewing"}, "%s/3": {"status": "waiting-checks"}, "%s/4": {"status": "reviewing"}}, "workers": {"d1": {"status": "running"}, "d2": {"status": "usage-stopped"}, "d3": {"status": "released"}, "d4": {"status": "done", "pr": "%s/1"}, "d5": {"status": "done", "pr": "%s/2"}, "d6": {"status": "done", "pr": "%s/3"}, "d7": {"status": "done", "pr": "%s/4"}}}\n' "$P" "$P" "$P" "$P" "$P" "$P" "$P" "$P" > "$RD/state.json"
start pace60 worker "$APP" --run "$RUN"
check "pace KIT-59: a running and a usage-stopped worker count; four done ones with open pull requests do not (2 at 60% hold)" sh -c "[ '$(act)' = hold ] && grep -q 'pace: 2 running, cap 2 at 60%' '$TMP/o.json'"
mkt pace40 40 "$FUT_S" 20 "$FUT_W" "$BEFORE_FUT"
start pace40 worker "$APP" --run "$RUN"
check "pace: from the run's state, 2 building workers at 40% start" sh -c "[ '$(act)' = start-claude ] && [ '$(field "$TMP/o.json" pace.running)' = 2 ]"
# KIT-59: four done workers with open pull requests and nothing building leave the cap free.
printf '{"settings": {"max_workers": 3}, "prs": {"%s/1": {"status": "reviewing"}, "%s/2": {"status": "reviewing"}, "%s/3": {"status": "reviewing"}, "%s/4": {"status": "reviewing"}}, "workers": {"d4": {"status": "done", "pr": "%s/1"}, "d5": {"status": "done", "pr": "%s/2"}, "d6": {"status": "done", "pr": "%s/3"}, "d7": {"status": "idle", "pr": "%s/4"}}}\n' "$P" "$P" "$P" "$P" "$P" "$P" "$P" "$P" > "$RD/state.json"
start pace60 worker "$APP" --run "$RUN"
check "pace KIT-59: four done or idle workers with open pull requests leave the cap free (0 running)" sh -c "[ '$(act)' = start-claude ] && [ '$(field "$TMP/o.json" pace.running)' = 0 ]"
# KIT-59: a fix round's parent (done, its pull request fixing) and its running child count once.
printf '{"settings": {"max_workers": 3}, "prs": {"%s/1": {"status": "fixing"}}, "workers": {"p1": {"status": "done", "pr": "%s/1"}, "c1": {"status": "running", "pr": "%s/1", "parent": "p1"}}}\n' "$P" "$P" "$P" > "$RD/state.json"
start pace60 worker "$APP" --run "$RUN"
check "pace KIT-59: a fix round and its parent count once (1 running at 60% starts)" sh -c "[ '$(act)' = start-claude ] && [ '$(field "$TMP/o.json" pace.running)' = 1 ]"
# Fails closed: a run whose state cannot be read holds a new worker, with a reason naming why.
rm -f "$RD/state.json"
start pace40 worker "$APP" --run "$RUN"
check "pace: a missing state.json holds a worker (fails closed)" sh -c "[ '$(act)' = hold ] && grep -q 'pace: the run.s state.json is missing' '$TMP/o.json'"
check "pace: a state hold exits 4 and shows applied" sh -c "[ '$(rc)' = 4 ] && [ '$(field "$TMP/o.json" pace.applied)' = true ]"
printf '{"workers": \n' > "$RD/state.json"
start pace40 worker "$APP" --run "$RUN"
check "pace: an unreadable state.json holds a worker" sh -c "[ '$(act)' = hold ] && grep -q 'state.json cannot be read' '$TMP/o.json'"
printf '[1, 2]\n' > "$RD/state.json"
start pace40 worker "$APP" --run "$RUN"
check "pace: a state.json that is not an object holds a worker" sh -c "[ '$(act)' = hold ] && grep -q 'not a JSON object' '$TMP/o.json'"
start pace40 worker "$APP" --run ".."
check "pace: an invalid run id holds a worker" sh -c "[ '$(act)' = hold ] && grep -q 'not a valid run id' '$TMP/o.json'"
start pace40 review "$APP" --run "$RUN"
check "pace: an unreadable state does not hold a review" is "$(act)" start-claude
start pace40 worker "$APP" --run "$RUN" --running 0 --max-workers 3
check "pace: --running (tests) stands in for an unreadable state" is "$(act)" start-claude
printf '%s\n' "$EMPTY_STATE" > "$RD/state.json"
check "pace: the threshold comes from the profile (limits.paceFrom), no constant in the script (KIT-27)" sh -c "! grep -q '^PACE_FROM = ' '$USAGE' && grep -q 'limits.paceFrom' '$USAGE'"

# ================================================================ the next check after a reset (KIT-25)

mkt nx_s 70 "$FUT_S" 20 "$FUT_W" "$BEFORE_FUT"
u read --from "$TMP/j/nx_s.json" > "$TMP/o.json"
check "next check: the 5-hour window past the pace threshold: one minute after its reset" is "$(field "$TMP/o.json" next_check)" "$FUT_S_NEXT"
check "next check: names the session window" is "$(field "$TMP/o.json" next_check_windows.0)" session
mkt nx_w 30 "$FUT_S" 90 "$FUT_W" "$BEFORE_FUT"
u read --from "$TMP/j/nx_w.json" > "$TMP/o.json"
check "next check: only the weekly holds work back: one minute after the weekly reset" is "$(field "$TMP/o.json" next_check)" "$FUT_W_NEXT"
mkt nx_both 90 "$FUT_S" 90 "$FUT_W" "$BEFORE_FUT"
u read --from "$TMP/j/nx_both.json" > "$TMP/o.json"
check "next check: both hold work back: the soonest reset wins" is "$(field "$TMP/o.json" next_check)" "$FUT_S_NEXT"
mkt nx_none 30 "$FUT_S" 20 "$FUT_W" "$BEFORE_FUT"
u read --from "$TMP/j/nx_none.json" > "$TMP/o.json"
check "next check: nothing holds work back: null" is "$(field "$TMP/o.json" next_check)" null
u read --from "$TMP/j/stale.json" > "$TMP/o.json"
check "next check: a stale window holds nothing back" is "$(field "$TMP/o.json" next_check)" null
u read --from "$TMP/j/c86.json" > "$TMP/o.json"
check "next check: a reset already in the past is never scheduled" is "$(field "$TMP/o.json" next_check)" null
check "next check: the soonest reset is still the planted one" is "$(field "$TMP/o.json" soonest_reset)" "$RESET_S_ISO"
: "$FUT_S_ISO"

# ================================================================ the personal layer (KIT-27)

PROFILE="$HERE/2026-12-11-profile.py"
P="$TMP/personal"
mkdir -p "$P"
pu() { ZEROE_AGENTIC_DIR="$P" python3 -I "$USAGE" "$@"; }
pstart() { local c=$1 k=$2 f=$3; shift 3; pu decide-start --kind "$k" --files "$f" --from "$TMP/j/$c.json" "$@" > "$TMP/o.json" 2> "$TMP/e.txt"; echo $? > "$TMP/rc"; }
prunning() { local c=$1 f=$2; shift 2; pu decide-running --files "$f" --from "$TMP/j/$c.json" "$@" > "$TMP/o.json" 2> "$TMP/e.txt"; echo $? > "$TMP/rc"; }
pshow() { ZEROE_AGENTIC_DIR="$P" python3 -I "$PROFILE" show > "$TMP/p.json" 2> "$TMP/e.txt"; }
setp() { printf '%s\n' "$1" > "$P/profile.json"; }
mk c85 85 20 "$OFF" 10 10

# No profile: the kit's defaults.
pshow
check "no profile: found is false, nothing refused, no needs-you item" sh -c "[ '$(field "$TMP/p.json" found)' = false ] && [ '$(field "$TMP/p.json" refused)' = '[]' ] && [ '$(field "$TMP/p.json" needs_you)' = '[]' ]"
check "no profile: the defaults" is "$(python3 -I -c 'import json,sys; s=json.load(open(sys.argv[1]))["settings"]; print(s["limits.homeStart"], s["limits.workerStart"], s["limits.paceFrom"], s["limits.maxWorkers"], s["credits.reserveUsd"], s["design.skill"], s["owner.githubRepoForLiveTests"])' "$TMP/p.json")" "85 85 60 3 None super-designer None"
check "no profile: both profile items are settled" sh -c "grep -q 'profile:unreadable:' '$TMP/p.json' && grep -q 'profile:refused:' '$TMP/p.json'"
check "no profile: get prints the default design skill" is "$(ZEROE_AGENTIC_DIR="$P" python3 -I "$PROFILE" get design.skill)" super-designer
check "no profile: get prints nothing for an unset repo" is "$(ZEROE_AGENTIC_DIR="$P" python3 -I "$PROFILE" get owner.githubRepoForLiveTests)" ""
ZEROE_AGENTIC_DIR="$P" python3 -I "$PROFILE" get no.such.key > /dev/null 2>&1; rc_bad=$?
check "get refuses an unknown key (exit 2)" is "$rc_bad" 2
pstart c85 worker "$APP"
check "no profile: a start at 85% on the one account is refused (decision 53)" sh -c "[ '$(act)' = hold ] && [ $(rc) = 4 ]"
pstart c50 worker "$APP"
check "no profile: a start at 50% goes on Claude" is "$(act)" start-claude
pu read --from "$TMP/j/room100.json" > "$TMP/o.json"
check "no profile: no reserve, so credits are not usable" sh -c "[ '$(field "$TMP/o.json" extra_usage.claude.credits_usable)' = false ] && [ '$(field "$TMP/o.json" credits.claude.reserve)' = null ] && [ '$(field "$TMP/o.json" extra_usage.claude.no_reserve)' = true ]"
check "no profile: the round line says no credit reserve in the profile" has "$TMP/o.json" "no credit reserve in the profile"
check "no profile, 100% with extra room: one non-blocking item saying no reserve is set" sh -c "[ '$(field "$TMP/o.json" needs_you.0.id)' = 'usage:claude-extra-usage:$(date -u +%F)' ] && [ '$(field "$TMP/o.json" needs_you.0.blocking)' = false ] && grep -q 'sets no credit reserve' '$TMP/o.json' && [ '$(field "$TMP/o.json" needs_you.1)' = null ]"
pu read --from "$TMP/j/c50.json" > "$TMP/o.json"
check "no profile, 50%: no needs-you item" is "$(field "$TMP/o.json" needs_you)" "[]"
pu read --from "$TMP/j/room100.json" > "$TMP/o.json"
check "no profile: read shows the profile it used" sh -c "[ '$(field "$TMP/o.json" profile.credit_reserve)' = null ] && [ '$(field "$TMP/o.json" profile.start_limits.home)' = 85 ] && [ '$(field "$TMP/o.json" profile.start_limits.applied)' = false ]"
prunning room100 "$APP"
check "no profile: at 100% with extra room, a worker stops (no credits without a reserve)" is "$(act)" worker-stop
pstart room100 worker "$APP"
check "no profile: at 100% with extra room, nothing starts" is "$(act)" hold

# The owner's stand-in profile, read through the reader.
setp "$OWNER_PROFILE"
pshow
check "the owner's stand-in: found, nothing refused, no needs-you item" sh -c "[ '$(field "$TMP/p.json" found)' = true ] && [ '$(field "$TMP/p.json" refused)' = '[]' ] && [ '$(field "$TMP/p.json" needs_you)' = '[]' ]"
check "the owner's stand-in: home start 95 and reserve 25 are kept" is "$(python3 -I -c 'import json,sys; s=json.load(open(sys.argv[1]))["settings"]; print(s["limits.homeStart"], s["credits.reserveUsd"])' "$TMP/p.json")" "95 25"
pstart c85 worker "$APP"
check "the owner's stand-in: home start 95 is shown, not applied; 85% still holds (new-oq-1)" is "$(act)" hold
pu read --from "$TMP/j/c50.json" > "$TMP/o.json"
check "the owner's stand-in: read shows home 95, applied by pick with two accounts" sh -c "[ '$(field "$TMP/o.json" profile.start_limits.home)' = 95 ] && [ '$(field "$TMP/o.json" profile.start_limits.applied)' = true ]"

# Out-of-limit values: refused with a message, the default used, one needs-you item.
setp '{"limits": {"homeStart": 96}}'
pshow
check "homeStart 96: refused, the default 85 holds" sh -c "[ '$(field "$TMP/p.json" refused.0.key)' = limits.homeStart ] && [ '$(field "$TMP/p.json" refused.0.default_used)' = 85 ] && grep -q '\"limits.homeStart\": 85' '$TMP/p.json'"
check "homeStart 96: the message names decision 60" has "$TMP/p.json" "must not pass 95"
check "homeStart 96: one non-blocking owner-step item" sh -c "[ '$(field "$TMP/p.json" needs_you.0.id)' = 'profile:refused:$(date -u +%F)' ] && [ '$(field "$TMP/p.json" needs_you.0.kind)' = owner-step ] && [ '$(field "$TMP/p.json" needs_you.0.blocking)' = false ] && [ '$(field "$TMP/p.json" needs_you.1)' = null ]"
setp '{"limits": {"homeStart": 95}}'
pshow
check "homeStart 95: allowed" is "$(field "$TMP/p.json" refused)" "[]"
for bad in 100 '"95"' true -1 0; do
  setp "{\"limits\": {\"homeStart\": $bad}}"
  pshow
  check "homeStart $bad: refused" is "$(field "$TMP/p.json" refused.0.key)" limits.homeStart
done
for bad in -5 0 '"25"' null; do
  setp "{\"credits\": {\"reserveUsd\": $bad}}"
  pshow
  if [ "$bad" = null ]; then
    check "reserveUsd null: the same as no reserve, nothing refused" is "$(field "$TMP/p.json" refused)" "[]"
  elif [ "$bad" = '"25"' ]; then
    check "reserveUsd \"25\" (text): refused, it must be a number" sh -c "[ '$(field "$TMP/p.json" refused.0.key)' = credits.reserveUsd ] && grep -q 'must be a number' '$TMP/p.json'"
  else
    check "reserveUsd $bad: refused (it would let credits pass the spend limit)" sh -c "[ '$(field "$TMP/p.json" refused.0.key)' = credits.reserveUsd ] && grep -q 'decision 63' '$TMP/p.json'"
  fi
done
setp '{"credits": {"reserveUsd": -5}}'
prunning room100 "$APP"
check "reserveUsd -5: refused, so no credits are spent: worker-stop" is "$(act)" worker-stop
check "reserveUsd -5: the decision carries the profile item" has "$TMP/o.json" "profile:refused:"
setp '{"limits": {"workerStart": 99, "paceFrom": 86, "maxWorkers": 11}, "design": {"skill": "../x"}, "owner": {"githubRepoForLiveTests": "not a repo"}}'
pshow
check "out-of-limit worker start, pace, workers, design skill and repo: each refused" is "$(python3 -I -c 'import json,sys; print(" ".join(sorted(r["key"] for r in json.load(open(sys.argv[1]))["refused"])))' "$TMP/p.json")" "design.skill limits.maxWorkers limits.paceFrom limits.workerStart owner.githubRepoForLiveTests"
check "several refusals: still one needs-you item" is "$(field "$TMP/p.json" needs_you.1)" null
for bad in a/.. a/.; do
  setp "{\"owner\": {\"githubRepoForLiveTests\": \"$bad\"}}"
  pshow
  check "repo $bad: refused with a message, as needs-you.py refuses it" sh -c "[ '$(field "$TMP/p.json" refused.0.key)' = owner.githubRepoForLiveTests ] && grep -q 'must be owner/repo' '$TMP/p.json'"
  check "repo $bad: the default (unset) is used" is "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["settings"]["owner.githubRepoForLiveTests"])' "$TMP/p.json")/$(ZEROE_AGENTIC_DIR="$P" python3 -I "$PROFILE" get owner.githubRepoForLiveTests)" "None/"
done
setp '{"owner": {"githubRepoForLiveTests": "a/.b"}}'
pshow
check "repo a/.b: allowed (only . and .. are refused)" is "$(field "$TMP/p.json" refused)" "[]"
setp '{"accounts": [{"name": "a", "role": "home"}, {"name": "b", "role": "home"}]}'
pshow
check "two home accounts: refused" is "$(field "$TMP/p.json" refused.0.key)" accounts
setp '{"secretToken": "x", "limits": {"homeStart": 90}}'
pshow
check "an unknown key is ignored and named, its value never shown" sh -c "[ '$(field "$TMP/p.json" ignored.0)' = secretToken ] && ! grep -q '\"x\"' '$TMP/p.json'"

# The Confluence pages per repo (KIT-106): read and checked by the one reader, never from a repo.
check "no profile: confluence is unset, so no repo syncs" is "$(rm -f "$P/profile.json"; ZEROE_AGENTIC_DIR="$P" python3 -I "$PROFILE" confluence Example/demo)" '{"entry": null, "repo": "Example/demo"}'
setp '{"confluence": {"Example/demo": {"site": "example.atlassian.net", "space": "~5551234", "parent": "Dev flow brainstorm", "pages": {"architecture": 1476427780, "how-the-kit-works": "1476788226"}}}}'
pshow
check "confluence: a good entry is kept, nothing refused, not listed as ignored" sh -c "[ '$(field "$TMP/p.json" refused)' = '[]' ] && [ '$(field "$TMP/p.json" ignored)' = '[]' ] && [ '$(field "$TMP/p.json" settings.confluence.Example/demo.space)' = '~5551234' ]"
check "confluence <repo>: its entry, page ids as strings" is "$(ZEROE_AGENTIC_DIR="$P" python3 -I "$PROFILE" confluence Example/demo | python3 -I -c 'import json,sys; e=json.load(sys.stdin)["entry"]; print(e["pages"]["architecture"], e["pages"]["how-the-kit-works"], e["site"])')" "1476427780 1476788226 example.atlassian.net"
check "confluence <repo>: another repo gets null" is "$(ZEROE_AGENTIC_DIR="$P" python3 -I "$PROFILE" confluence Example/other)" '{"entry": null, "repo": "Example/other"}'
ZEROE_AGENTIC_DIR="$P" python3 -I "$PROFILE" confluence '../x' > /dev/null 2>&1; rc_bad=$?
check "confluence <repo>: a repo that is not owner/name, exit 2" is "$rc_bad" 2
for bad in '{"pages": {"architecture": "12a"}, "space": "S"}' '{"pages": {"architecture": "1"}, "space": "S P"}' '{"pages": {}, "space": "S"}' '{"pages": {"a b": "1"}, "space": "S"}' '{"pages": {"a": "1"}, "space": "S", "site": "http://x/"}' '{"pages": {"a": "1"}, "space": "S", "extra": 1}' '{"pages": {"a": true}, "space": "S"}'; do
  setp "{\"confluence\": {\"Example/demo\": $bad, \"Example/ok\": {\"space\": \"OK\", \"pages\": {\"a\": \"1\"}}}}"
  pshow
  check "confluence $bad: refused whole, one item, no repo syncs" sh -c "[ '$(field "$TMP/p.json" refused.0.key)' = confluence ] && [ '$(field "$TMP/p.json" settings.confluence)' = null ] && [ '$(field "$TMP/p.json" needs_you.0.id)' = 'profile:refused:$(date -u +%F)' ]"
done
setp '{"confluence": {"not a repo": {"space": "S", "pages": {"a": "1"}}}}'
pshow
check "confluence: a key that is not owner/name is refused" is "$(field "$TMP/p.json" refused.0.key)" confluence

# An unreadable profile: ignored whole, the defaults hold, one item.
printf '{"limits": \n' > "$P/profile.json"
pshow
check "invalid JSON: ignored, one unreadable item" sh -c "[ '$(field "$TMP/p.json" needs_you.0.id)' = 'profile:unreadable:$(date -u +%F)' ] && [ '$(field "$TMP/p.json" needs_you.1)' = null ] && grep -q 'not valid JSON' '$TMP/p.json'"
pu read --from "$TMP/j/c50.json" > "$TMP/o.json"
check "invalid JSON: usage read lists the item among its needs-you" has "$TMP/o.json" "profile:unreadable:"
check "invalid JSON: usage read still answers with the defaults" is "$(field "$TMP/o.json" profile.pace_from)" 60
setp '[1, 2]'
pshow
check "a profile that is not an object: ignored" has "$TMP/p.json" "profile:unreadable:"

# Settings that are applied: pace from and max workers.
setp '{"limits": {"paceFrom": 40, "maxWorkers": 2}}'
mkt ppace50 50 "$FUT_S" 20 "$FUT_W" "$BEFORE_FUT"
pstart ppace50 worker "$APP" --running 1
check "paceFrom 40, maxWorkers 2: at 50% with 1 running the cap is 1, so it holds" sh -c "[ '$(act)' = hold ] && grep -q 'pace: 1 running, cap 1 at 50%' '$TMP/o.json' && [ '$(field "$TMP/o.json" pace.from)' = 40 ] && [ '$(field "$TMP/o.json" pace.max_workers)' = 2 ]"
setp "$OWNER_PROFILE"
pstart ppace50 worker "$APP" --running 1
check "the owner's stand-in at 50% with 1 running: starts (pace from 60, 3 workers)" is "$(act)" start-claude
check "the usage and profile scripts wrote nothing beyond the test's profile" is "$(cd "$P" && find . -type f | sort | tr '\n' ' ')" "./profile.json "

# ================================================================ the account pick (KIT-4, decision 58)
# Two accounts from the profile: the home account, read from the stand-in `orca account list`, and
# a worker account, read from a saved /usage screen. Every path is in $TMP: a stand-in main
# ~/.claude, the worker account's Orca profile home, the screens folder and a workspace.

A="$TMP/acct"; WH="$A/worker home"; MAIN="$A/main-claude"; SCR="$A/screens"; WS="$A/repos/app-workspaces/ws-one"
mkdir -p "$WH" "$MAIN" "$SCR" "$WS"
export ZEROE_MAIN_CLAUDE_DIR="$MAIN"
HOOKS='{"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "guard"}]}]}'
printf '{"hooks": %s, "enabledPlugins": {"zeroe-agentic@zeroe": true}}\n' "$HOOKS" > "$MAIN/settings.json"
kit_ok() { printf '{"hooks": %s, "enabledPlugins": {"zeroe-agentic@zeroe": true}}\n' "$HOOKS" > "$WH/settings.json"; }
kit_ok
trust() { printf '{"projects": {"%s": {"hasTrustDialogAccepted": %s}}}\n' "$A/repos/app-workspaces" "$1" > "$WH/.claude.json"; }
trust true
two_accounts() {
  setp "{\"accounts\": [{\"name\": \"home\", \"role\": \"home\"}, {\"name\": \"hz worker\", \"role\": \"worker\", \"orcaProfileHome\": \"$WH\"}], \"limits\": {\"homeStart\": 95, \"workerStart\": ${1:-85}, \"paceFrom\": 60, \"maxWorkers\": 3}, \"credits\": {\"reserveUsd\": 25}}"
}
two_accounts
# Resets two and nine days from now, in UTC, as the /usage screen writes them, and their ISO times.
read -r RS_TXT RS_ISO RW_TXT RW_ISO RS_NEXT <<<"$(python3 -I -c '
from datetime import datetime, timedelta, timezone
n = datetime.now(timezone.utc).replace(second=0, microsecond=0)
s = (n + timedelta(days=2)).replace(hour=15, minute=0); w = (n + timedelta(days=9)).replace(hour=15, minute=0)
f = lambda t: t.strftime("%b_%d,_3pm_(UTC)").replace("_0", "_").replace("_", " ").replace(" ", "~")
print(f(s), s.strftime("%Y-%m-%dT%H:%M:%SZ"), f(w), w.strftime("%Y-%m-%dT%H:%M:%SZ"), (s + timedelta(minutes=1)).strftime("%Y-%m-%dT%H:%M:%SZ"))')"
RS_TXT=${RS_TXT//\~/ }; RW_TXT=${RW_TXT//\~/ }
# scr <session %> <weekly %> [credits line] [session reset text]: the worker account's saved /usage screen
scr() {
  printf '\033[1m Current session\033[0m\n ████ %s%% used\n Resets %s\n\n Current week (all models)\n ██ %s%% used\n Resets %s\n\n Current week (Fable)\n 5%% used\n Resets %s\n\n Usage credits\n %s\n' \
    "$1" "${4:-$RS_TXT}" "$2" "$RW_TXT" "$RW_TXT" "${3:-\$0 / \$0 spent}" > "$SCR/hz worker.txt"
}
age_screen() { python3 -I -c 'import os,sys,time; t=time.time()-int(sys.argv[2])*60; os.utime(sys.argv[1], (t, t))' "$SCR/hz worker.txt" "$1"; }
# ppick <home case> <kind> [args]: runs pick, keeps out/err/rc
ppick() { local c=$1 k=$2; shift 2; pu pick --kind "$k" --files "$APP" --from "$TMP/j/$c.json" --screens "$SCR" --workspace "$WS" "$@" > "$TMP/o.json" 2> "$TMP/e.txt"; echo $? > "$TMP/rc"; }
# prun <home case> <account>: decide-running for a worker on that account
prun() { local c=$1 n=$2; shift 2; pu decide-running --files "$APP" --from "$TMP/j/$c.json" --screens "$SCR" --account "$n" "$@" > "$TMP/o.json" 2> "$TMP/e.txt"; echo $? > "$TMP/rc"; }
acc() { field "$TMP/o.json" account; }
for h in 30 40 90 95 96; do mkt "h$h" "$h" "$FUT_S" 20 "$FUT_W" "$BEFORE_FUT"; done

scr 40 20
ppick h40 worker
check "pick: the worker account at 40%: a start goes on it" sh -c "[ '$(act)' = start-claude ] && [ '$(acc)' = 'hz worker' ] && [ $(rc) = 0 ]"
check "pick: gives the worker account's config folder and its trust" sh -c "[ '$(field "$TMP/o.json" config_dir)' = '$WH' ] && [ '$(field "$TMP/o.json" trusted)' = true ]"
check "pick: the round line shows each account's figure and the expected use (G74)" sh -c "grep -q 'expected use 2 points' '$TMP/o.json' && grep -q 'hz worker 40% room' '$TMP/o.json' && grep -q 'home 40% room' '$TMP/o.json'"
check "pick: the screen's Fable window is shown, not counted" is "$(field "$TMP/o.json" accounts.1.others.Fable)" 5.0
check "pick: the screen's \$0 / \$0 reads as credits used up" is "$(field "$TMP/o.json" accounts.1.extra_usage)" used-up
scr 90 20
ppick h40 worker
check "pick: the worker account at 90% (limit 85): a start goes on the home account" sh -c "[ '$(act)' = start-claude ] && [ '$(acc)' = home ] && [ '$(field "$TMP/o.json" config_dir)' = null ]"
check "pick: the next check is one minute after the worker account's planted reset" is "$(field "$TMP/o.json" next_check)" "$RS_NEXT"
ppick h96 worker
check "pick: the worker account at 90% and the home account at 96%: nothing starts" sh -c "[ '$(act)' = hold ] && [ $(rc) = 4 ] && grep -q 'no Claude account has room' '$TMP/o.json'"
check "pick: both full, the worker account resets first: the next check is its reset, not the home one" is "$(field "$TMP/o.json" next_check)" "$RS_NEXT"
ppick h90 worker
check "pick: both at 90%: a start goes on the home account (decision 60)" sh -c "[ '$(act)' = start-claude ] && [ '$(acc)' = home ]"
scr 100 30
ppick h40 worker
check "pick: the worker account at 100%, the home account at 40%: the home account" is "$(acc)" home
# The worker account's session reset has passed: the 100% screen, taken 20 minutes ago, reset 10 ago.
PASSED=$(python3 -I -c 'from datetime import datetime, timedelta, timezone; t=datetime.now(timezone.utc)-timedelta(minutes=10); print(t.strftime("%I:%M%p (UTC)").lstrip("0").lower().replace("(utc)", "(UTC)"))')
scr 100 30 '$0 / $0 spent' "$PASSED"
age_screen 20
ppick h40 worker
check "pick: after the worker account's planted reset, the next start goes back to it" sh -c "[ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" accounts.1.session)' = 0.0 ]"
scr 85 20
ppick h95 worker
check "pick: every worker account at 85% or more and the home account at 95%: nothing starts" sh -c "[ '$(act)' = hold ] && [ $(rc) = 4 ]"
scr 97 20
ppick h40 worker
check "pick: workerStart 85: the worker account at 97% sends the start home" is "$(acc)" home
two_accounts 98
ppick h40 worker
check "pick: workerStart 98 (the owner, 12 Dec): the worker account at 97% takes the start" is "$(acc)" 'hz worker'
ppick h40 coordinator
check "coordinator: 97 of 98 sends the start home, unlike a worker" sh -c "[ '$(acc)' = home ] && [ '$(field "$TMP/o.json" accounts.1.room)' = false ]"
scr 20 94
ppick h95 coordinator
check "coordinator: four weekly points and no home room hold the start" sh -c "[ $(rc) = 4 ] && [ '$(act)' = hold ]"
scr 20 93
ppick h95 coordinator
check "coordinator: five points suffice even when reviews would wait" is "$(acc)" 'hz worker'
scr 98 20
ppick h40 worker
check "pick: workerStart 98: at 98% the home account takes it as backup" is "$(acc)" home
pshow
check "profile: workerStart 98 is allowed" is "$(field "$TMP/p.json" refused)" "[]"
two_accounts 99
pshow
check "profile: workerStart 99 is refused" is "$(field "$TMP/p.json" refused.0.key)" limits.workerStart
two_accounts

# Reviews: decision 60 holds every review when the home account is at 95% or more.
scr 40 20
ppick h96 review
check "pick: a review with the home account at 96% waits, whatever the worker account shows" sh -c "[ '$(act)' = hold ] && grep -q 'decision 60' '$TMP/o.json'"
ppick h40 review
check "pick: a review goes on the worker account, expected use 1" sh -c "[ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" expected_use)' = 1 ]"

# No reading, an old one, an unreadable one.
rm -f "$SCR/hz worker.txt"
ppick h40 worker
check "pick: no saved screen: read-first (exit 5), naming the account" sh -c "[ '$(act)' = read-first ] && [ $(rc) = 5 ] && [ '$(field "$TMP/o.json" need_read.0)' = 'hz worker' ]"
trust false
ppick h40 worker --agent claude
check "pick: missing screen names the worker's missing trust before suggesting a read" sh -c "[ $(rc) = 5 ] && grep -q 'hz worker has not trusted' '$TMP/e.txt' && grep -q 'Yes, I trust this folder' '$TMP/o.json' && [ '$(field "$TMP/o.json" needs_you.0.blocking)' = true ]"
rm "$WH/.claude.json"
ppick h40 worker --agent claude
check "pick: unverifiable trust is distinct from a refused folder" sh -c "[ $(rc) = 5 ] && grep -q 'Cannot verify folder trust' '$TMP/e.txt' && [ '$(field "$TMP/o.json" needs_you)' = '[]' ]"
trust true
scr 40 20; age_screen 40
ppick h40 worker
check "pick: a screen 40 minutes old: read-first" is "$(act)" read-first
printf 'Something else on the screen\n' > "$SCR/hz worker.txt"
ppick h40 worker
check "pick: an unreadable screen: skipped, home picked, one failure item" sh -c "[ '$(acc)' = home ] && [ '$(field "$TMP/o.json" needs_you.0.id)' = 'account:unread:hz-worker:$(date -u +%F)' ] && [ '$(field "$TMP/o.json" needs_you.0.blocking)' = false ]"
# A cut-off, reworded or impossible screen is unreadable, never a low figure (fix round 1).
unread_case() {  # unread_case "<name>" <screen text, printf format> [its one argument]
  printf "$2" "${3:-}" > "$SCR/hz worker.txt"
  ppick h40 worker
  check "pick: $1: unreadable, the worker account is not chosen" sh -c "[ '$(acc)' = home ] && grep -q 'account:unread:hz-worker' '$TMP/o.json' && grep -q 'does not show both' '$TMP/o.json'"
}
unread_case "a screen with the session window only" ' Current session\n 10%% used\n Resets %s\n' "$RS_TXT"
unread_case "a screen with the weekly window only" ' Current week (all models)\n 10%% used\n Resets %s\n' "$RW_TXT"
unread_case "a renamed weekly heading" ' Current session\n 10%% used\n Current week (all models incl. Fable)\n 100%% used\n'
unread_case "a figure of 101 percent" ' Current session\n 10%% used\n Current week (all models)\n 20%% used\n Current week (Fable)\n 101%% used\n'

# The kit check (decision 58 part 4) and the trust check (G87).
scr 40 20
printf '{"hooks": %s, "enabledPlugins": {}}\n' "$HOOKS" > "$WH/settings.json"
ppick h40 worker
check "pick: a profile whose settings lack the kit is refused; home picked; the item says why" sh -c "[ '$(acc)' = home ] && [ '$(field "$TMP/o.json" needs_you.0.id)' = 'account:kit:hz-worker:$(date -u +%F)' ] && grep -q 'does not turn zeroe-agentic on' '$TMP/o.json'"
printf '{"hooks": {}, "enabledPlugins": {"zeroe-agentic@zeroe": true}}\n' > "$WH/settings.json"
ppick h40 worker
check "pick: a profile whose hooks differ from the main ones is refused" sh -c "[ '$(acc)' = home ] && grep -q 'hooks block differs' '$TMP/o.json'"
kit_ok
trust false
ppick h40 worker
check "pick: the worker account has not trusted the repo: home picked, one non-blocking trust item" sh -c "[ '$(acc)' = home ] && [ '$(field "$TMP/o.json" needs_you.0.id)' = 'trust:hz-worker:app-workspaces' ] && [ '$(field "$TMP/o.json" needs_you.0.blocking)' = false ]"
ppick h96 worker
check "pick: untrusted and the home account full: held, and the trust item blocks" sh -c "[ '$(act)' = hold ] && [ '$(field "$TMP/o.json" needs_you.0.blocking)' = true ]"
trust true

# A worktree's trust lives under its repo's main checkout (KIT-252): Claude Code records it there,
# not under the worktree's own path. Stand-in repos, each with a worktree, outside $A and outside
# every folder the stand-in .claude.json trusts; a run whose state records the trusted repo.
TR="$TMP/trust-repos"; GOOD="$TR/main/good-repo"; BAD="$TR/main/bad-repo"; WSF="$TR/workspaces/good-repo"
mkdir -p "$GOOD" "$BAD" "$WSF" "$TR/workspaces/bad-repo" "$TR/plain/sub/leaf"
tgit() { git -c core.hooksPath=/dev/null -c user.name=stand-in -c user.email=stand-in@example.com -C "$@"; }
for r in "$GOOD" "$BAD"; do
  tgit "$r" init -q && tgit "$r" commit -q --allow-empty -m "stand-in repo"
done
tgit "$GOOD" worktree add -q -b wt-one "$WSF/wt-one"
tgit "$BAD" worktree add -q -b wt-bad "$TR/workspaces/bad-repo/wt-bad"
TRUN=run_usage_trust
mkdir -p "$P/coordinator/$TRUN"
printf '{"settings": {"max_workers": 3}, "prs": {}, "workers": {}, "repo_path": "%s"}\n' "$GOOD" > "$P/coordinator/$TRUN/state.json"
trust_at() { printf '{"projects": {"%s": {"hasTrustDialogAccepted": true}}}\n' "$1" > "$WH/.claude.json"; }
# tpick <workspace> [args]: pick a worker start for that workspace, the home account at 40%
tpick() { local w=$1; shift; pu pick --kind worker --files "$APP" --from "$TMP/j/h40.json" --screens "$SCR" --workspace "$w" "$@" > "$TMP/o.json" 2> "$TMP/e.txt"; echo $? > "$TMP/rc"; }
trust_at "$GOOD"
tpick "$WSF/wt-one"
check "trust: a worktree of a trusted main checkout is trusted; the start goes on the worker account (KIT-252)" sh -c "[ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" trusted)' = true ] && [ '$(field "$TMP/o.json" needs_you)' = '[]' ]"
tpick "$WSF/new-one" --run "$TRUN"
check "trust: a workspace not made yet, of the run's trusted repo, is trusted" sh -c "[ ! -e '$WSF/new-one' ] && [ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" trusted)' = true ]"
tpick "$WSF/new-one"
check "trust: no run cannot lend a planned workspace its repo's trust" sh -c "[ '$(acc)' = home ] && [ '$(field "$TMP/o.json" needs_you.0.id)' = 'trust:hz-worker:good-repo' ] && grep -q 'has not trusted new-one' '$TMP/o.json'"
tpick "$TR/workspaces/bad-repo/wt-bad" --run "$TRUN"
check "trust: a worktree of an untrusted repo is not trusted, even with a run whose repo is trusted" sh -c "[ '$(acc)' = home ] && [ '$(field "$TMP/o.json" needs_you.0.id)' = 'trust:hz-worker:bad-repo' ] && grep -q 'has not trusted bad-repo' '$TMP/o.json'"
tpick "$TR/plain/sub/leaf" --run "$TRUN"
check "trust: an existing folder outside any repo takes nothing from the run's repo" sh -c "[ '$(acc)' = home ] && grep -q 'has not trusted leaf' '$TMP/o.json'"
trust_at "$TR/plain"
tpick "$TR/plain/sub/leaf"
check "trust: a folder under a trusted folder still is" sh -c "[ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" trusted)' = true ]"
trust_at "$WSF/wt-one"
tpick "$WSF/new-one" --run "$TRUN"
check "trust: a sibling worktree's own trust never counts for a new workspace" sh -c "[ '$(acc)' = home ] && [ '$(field "$TMP/o.json" needs_you.0.id)' = 'trust:hz-worker:good-repo' ]"
trust_at "$BAD"
tpick "$WSF/wt-one" --run "$TRUN"
check "trust: another repo's trusted main checkout never counts" is "$(acc)" home
trust_at "$TR/main"
tpick "$WSF/wt-one"
check "trust: a folder above the main checkout counts as the main checkout's trust" is "$(acc)" 'hz worker'
trust_at "$GOOD"
scr 30 20
prun h95 home --workspace "$WSF/wt-one"
check "trust: a running worker in a worktree of the trusted repo can move to the worker account" sh -c "[ '$(act)' = move ] && [ '$(field "$TMP/o.json" to)' = 'hz worker' ]"
trust_at "$BAD"
prun h95 home --workspace "$WSF/wt-one" --run "$TRUN"
check "trust: a running worker in a worktree of an untrusted repo does not move there" sh -c "[ '$(act)' != move ]"
# A workspace borrows the main checkout's trust only as one of that repo's registered worktrees
# (KIT-257): a `.git` planted in another folder points git at the trusted repo, and must not count.
# A workspace not made yet borrows it only directly in the repo's workspaces folder or inside its
# main checkout.
PL="$TR/planted"; mkdir -p "$PL/file-wt" "$PL/file-main" "$PL/dir-common/.git" "$PL/link-git" "$TR/elsewhere"
printf 'gitdir: %s\n' "$GOOD/.git/worktrees/wt-one" > "$PL/file-wt/.git"
printf 'gitdir: %s\n' "$GOOD/.git" > "$PL/file-main/.git"
printf 'ref: refs/heads/wt-one\n' > "$PL/dir-common/.git/HEAD"
printf '%s\n' "$GOOD/.git" > "$PL/dir-common/.git/commondir"
ln -s "$WSF/wt-one/.git" "$PL/link-git/.git"
trust_at "$GOOD"
scr 40 20
tpick "$WSF/wt-one" --run "$TRUN"
check "trust: a real worktree of the trusted repo is still trusted (KIT-257)" sh -c "[ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" trusted)' = true ]"
tpick "$PL/file-wt" --run "$TRUN"
check "trust: a planted .git file whose gitdir names the trusted repo's worktree record is not trusted; the reason says so" sh -c "[ \"\$(git -C '$PL/file-wt' rev-parse --path-format=absolute --git-common-dir)\" = '$GOOD/.git' ] && [ '$(acc)' = home ] && grep -q 'records that worktree at another folder' '$TMP/o.json'"
tpick "$PL/file-main" --run "$TRUN"
check "trust: a planted .git file whose gitdir names the trusted repo's .git is not trusted" sh -c "[ \"\$(git -C '$PL/file-main' rev-parse --path-format=absolute --git-common-dir)\" = '$GOOD/.git' ] && [ '$(acc)' = home ] && grep -q 'not a worktree record' '$TMP/o.json'"
tpick "$PL/dir-common" --run "$TRUN"
check "trust: a planted .git folder whose commondir names the trusted repo is not trusted" sh -c "[ \"\$(git -C '$PL/dir-common' rev-parse --path-format=absolute --git-common-dir)\" = '$GOOD/.git' ] && [ '$(acc)' = home ] && grep -q 'not a plain file' '$TMP/o.json'"
tpick "$PL/link-git" --run "$TRUN"
check "trust: a .git symlinked to a real worktree's .git is not trusted" sh -c "[ '$(acc)' = home ] && grep -q 'not a plain file' '$TMP/o.json'"
tpick "$TR/elsewhere/new-two" --run "$TRUN"
check "trust: a workspace not made yet outside the run's repo's workspaces folder is not trusted; the reason says so" sh -c "[ ! -e '$TR/elsewhere/new-two' ] && [ '$(acc)' = home ] && grep -q 'neither directly in the workspaces folder' '$TMP/o.json'"
tpick "$WSF/deeper/new-three" --run "$TRUN"
check "trust: a workspace not made yet below, not directly in, the workspaces folder is not trusted" is "$(acc)" home
tpick "$WSF/new-one" --run "$TRUN"
check "trust: a workspace not made yet directly in the run's repo's workspaces folder is trusted" sh -c "[ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" trusted)' = true ]"
tpick "$GOOD/sub/new-four" --run "$TRUN"
check "trust: a workspace not made yet inside the run's repo's main checkout is trusted" is "$(acc)" 'hz worker'
scr 30 20
prun h95 home --workspace "$PL/file-wt" --run "$TRUN"
check "trust: a running worker in a planted workspace is not offered a move to the account that trusts the repo" sh -c "[ '$(act)' != move ] && [ '$(field "$TMP/o.json" to)' != 'hz worker' ]"
rm -rf "$P/coordinator/$TRUN"
scr 40 20
# A workspace not made yet also finds its workspaces folder in the run's own record (KIT-302): the
# parent of each worktree the run's state.json records, since `git worktree list` forgets a
# workspace once it is removed. A repo with no linked worktree, its workspaces folder empty.
LONE="$TR/main/lone-repo"; LWS="$TR/workspaces/lone-repo"; FH="$TR/homes/owner"
mkdir -p "$LONE" "$LWS" "$FH" "$TR/scratch" "$TR/linkws"
tgit "$LONE" init -q && tgit "$LONE" commit -q --allow-empty -m "stand-in repo"
LRUN=run_usage_lone
mkdir -p "$P/coordinator/$LRUN"
# lstate <worktree>...: the run's state, on the lone repo, with one released worker per worktree.
# Its settings.workspaces_root is $LROOT (KIT-312: a recorded parent counts only inside it); an
# empty LROOT leaves the setting out, so the default ~/orca/workspaces applies.
LROOT="$TR/workspaces"
lstate() {
  local ws="" n=0 w root=""
  for w in "$@"; do n=$((n + 1)); ws="$ws${ws:+, }\"d$n\": {\"status\": \"released\", \"worktree\": \"$w\"}"; done
  [ -n "$LROOT" ] && root=", \"workspaces_root\": \"$LROOT\""
  printf '{"settings": {"max_workers": 3%s}, "prs": {}, "workers": {%s}, "repo_path": "%s"}\n' "$root" "$ws" "$LONE" > "$P/coordinator/$LRUN/state.json"
}
# With the stand-in home folder as HOME: HOME="$FH" tpick ... (bash hands the assignment to the
# commands the function runs).
trust_at "$LONE"
lstate
HOME="$FH" tpick "$LWS/new-one" --run "$LRUN"
check "run record: no linked worktree and none recorded: not trusted; the reason names git and the run's state" sh -c "[ '$(acc)' = home ] && grep -q \"read git's worktree list and the run's state (0 worktree folders)\" '$TMP/o.json'"
lstate "$LWS/gone-one"
HOME="$FH" tpick "$LWS/new-one" --run "$LRUN"
check "run record: no linked worktree, but the run's state records one in the workspaces folder: trusted" sh -c "[ ! -e '$LWS/gone-one' ] && [ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" trusted)' = true ]"
HOME="$FH" tpick "$LWS/new-one"
check "run record: with no --run the answer is today's (not trusted, no run names its repo)" sh -c "[ '$(acc)' = home ] && grep -q 'no run names its repo' '$TMP/o.json'"
HOME="$FH" tpick "$LWS/deeper/new-two" --run "$LRUN"
check "run record: a path two levels down in the recorded workspaces folder is not trusted" is "$(acc)" home
tgit "$LONE" worktree add -q -b stale-one "$TR/scratch/stale-one"
tgit "$LONE" worktree add -q -b stale-two "$TR/scratch/stale-two"
lstate
HOME="$FH" tpick "$LWS/new-one" --run "$LRUN"
check "run record: stale worktrees elsewhere and nothing recorded: not trusted" sh -c "[ '$(acc)' = home ] && grep -q 'neither directly in the workspaces folder of the run.s repo ($TR/scratch)' '$TMP/o.json'"
lstate "$TR/scratch/stale-one" "$LWS/gone-one" "$LWS/gone-two"
HOME="$FH" tpick "$LWS/new-one" --run "$LRUN"
check "run record: stale worktrees elsewhere plus the run's state: trusted" sh -c "[ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" trusted)' = true ]"
# The next four cases set the workspaces root to $TR, so each still tests its own filter.
LROOT="$TR"
lstate "$FH/gone-home" "/gone-root" "$FH"
HOME="$FH" tpick "$FH/new-three" --run "$LRUN"
check "run record: a recorded worktree whose parent is the home folder is ignored" sh -c "[ '$(acc)' = home ] && grep -q \"the run's state (0 worktree folders)\" '$TMP/o.json'"
HOME="$FH" tpick "/new-root-ws-kit302" --run "$LRUN"
check "run record: a recorded worktree whose parent is / is ignored" sh -c "[ ! -e /new-root-ws-kit302 ] && [ '$(acc)' = home ]"
HOME="$FH" tpick "$TR/homes/sibling" --run "$LRUN"
check "run record: a worktree recorded as the home folder lends no trust to the home folder's siblings" is "$(acc)" home
ln -s "$TR/scratch/stale-one" "$TR/linkws/wt-link"
lstate "$TR/linkws/wt-link"
HOME="$FH" tpick "$TR/linkws/new-four" --run "$LRUN"
check "run record: a recorded worktree that is a symlink is ignored" sh -c "[ -L '$TR/linkws/wt-link' ] && [ '$(acc)' = home ] && grep -q \"the run's state (0 worktree folders)\" '$TMP/o.json'"
lstate "$TR/planted/file-wt"
HOME="$FH" tpick "$TR/planted/new-five" --run "$LRUN"
check "run record: a recorded folder that is not a worktree of the run's repo is ignored" is "$(acc)" home
# A stale record lends a folder only inside the run's settings.workspaces_root (KIT-312), checked
# with realpath: a record checked only by its shape, such as <home>/Documents/gone, lends nothing.
mkdir -p "$FH/Documents" "$FH/orca/workspaces/lone-repo"
LROOT=""
lstate "$FH/Documents/gone"
HOME="$FH" tpick "$FH/Documents/new-six" --run "$LRUN"
check "run record: a stale record outside the default workspaces root (~/orca/workspaces) is ignored" sh -c "[ ! -e '$FH/Documents/gone' ] && [ '$(acc)' = home ] && grep -q \"the run's state (0 worktree folders)\" '$TMP/o.json'"
lstate "$FH/orca/workspaces/lone-repo/gone"
HOME="$FH" tpick "$FH/orca/workspaces/lone-repo/new-seven" --run "$LRUN"
check "run record: a stale record inside the default workspaces root is kept: trusted" sh -c "[ ! -e '$FH/orca/workspaces/lone-repo/gone' ] && [ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" trusted)' = true ]"
LROOT="$TR/workspaces"
mkdir -p "$TR/outside"
lstate "$TR/outside/gone-x"
HOME="$FH" tpick "$TR/outside/new-eight" --run "$LRUN"
check "run record: a stale record outside the run's own workspaces_root is ignored" sh -c "[ '$(acc)' = home ] && grep -q \"the run's state (0 worktree folders)\" '$TMP/o.json'"
ln -s "$TR/workspaces" "$TR/rootlink"
LROOT="$TR/rootlink"
lstate "$LWS/gone-one"
HOME="$FH" tpick "$LWS/new-one" --run "$LRUN"
check "run record: a workspaces_root given through a symlink is resolved; a record inside it is kept" sh -c "[ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" trusted)' = true ]"
LROOT="orca/workspaces"
lstate "$LWS/gone-one"
HOME="$FH" tpick "$LWS/new-one" --run "$LRUN"
check "run record: a relative workspaces_root lends nothing; the reason says so" sh -c "[ '$(acc)' = home ] && grep -q 'settings.workspaces_root is not an absolute path' '$TMP/o.json'"
LROOT="$TR/workspaces"
rm -rf "$P/coordinator/$LRUN"
# A "not trusted" reason is cleaned (KIT-312): a path read from a planted `.git` can carry an ANSI
# escape or a control character, and must not reach the answer or the terminal as one.
ESCR="$TR/main/esc"$'\e'"[31mrepo"$'\a'
mkdir -p "$ESCR" "$PL/esc-plant"
tgit "$ESCR" init -q && tgit "$ESCR" commit -q --allow-empty -m "stand-in repo"
tgit "$ESCR" worktree add -q -b esc-wt "$TR/workspaces/esc-wt"
printf 'gitdir: %s\n' "$ESCR/.git/worktrees/esc-wt" > "$PL/esc-plant/.git"
tpick "$PL/esc-plant"
check "trust: a reason holding a planted path with an ANSI escape and a bell is cleaned" sh -c "[ '$(acc)' = home ] && grep -qF 'esc [31mrepo  records that worktree at another folder' '$TMP/o.json' && ! grep -qF '\\u001b' '$TMP/o.json' && ! grep -qF '\\u0007' '$TMP/o.json' && ! grep -q \"\$(printf '\\033')\" '$TMP/o.json' '$TMP/e.txt'"
# A worktree recorded with relative paths (git's worktree.useRelativePaths form, written by hand
# so it runs on any git): its record's gitdir file and its .git file both relative (#183, new-2).
tgit "$LONE" worktree add -q -b rel-one "$LWS/rel-one"
printf '%s\n' "../../../../../workspaces/lone-repo/rel-one/.git" > "$LONE/.git/worktrees/rel-one/gitdir"
printf 'gitdir: %s\n' "../../../main/lone-repo/.git/worktrees/rel-one" > "$LWS/rel-one/.git"
tpick "$LWS/rel-one"
check "trust: a worktree with relative records of a trusted main checkout is trusted" sh -c "[ \"\$(git -C '$LWS/rel-one' rev-parse --path-format=absolute --git-common-dir)\" = '$LONE/.git' ] && [ '$(acc)' = 'hz worker' ] && [ '$(field "$TMP/o.json" trusted)' = true ]"
printf '%s\n' "../../../../../workspaces/lone-repo/other/.git" > "$LONE/.git/worktrees/rel-one/gitdir"
tpick "$LWS/rel-one"
check "trust: a relative record that points at another folder is not trusted" sh -c "[ '$(acc)' = home ] && grep -q 'records that worktree at another folder' '$TMP/o.json'"
scr 40 20
trust true

# Running workers (decision 58 part 6).
scr 100 30
prun h30 'hz worker'
check "running: on the worker account at 100% with the home account at 30%: moved there with a resume note" sh -c "[ '$(act)' = move ] && [ '$(field "$TMP/o.json" to)' = home ] && grep -q 'resume note' '$TMP/o.json'"
scr 30 20
prun h95 home
check "running: on the home account at 95% with the worker account at 30%: moved to it" sh -c "[ '$(act)' = move ] && [ '$(field "$TMP/o.json" to)' = 'hz worker' ] && [ '$(field "$TMP/o.json" to_config_dir)' = '$WH' ]"
trust false
prun h95 home --workspace "$WS"
check "running: a move never goes to an account that has not trusted the workspace (G87)" sh -c "[ '$(act)' != move ]"
trust true
prun h95 home --workspace "$WS"
check "running: with the workspace trusted, the move goes ahead" sh -c "[ '$(act)' = move ]"
scr 90 20
prun h95 home
check "running: on the home account at 95%, no account below its limit: worker-stop, restart after the reset with --retry-of" sh -c "[ '$(act)' = worker-stop ] && [ '$(field "$TMP/o.json" restart_after)' = '$FUT_S_ISO' ] && grep -q 'retry-of' '$TMP/o.json'"
check "running: the answer's next check is the worker account's reset, the soonest of any account at its limit" is "$(field "$TMP/o.json" next_check)" "$RS_NEXT"
scr 90 20
prun h40 'hz worker'
check "running: the worker account at 90% (below 100%): the worker is not moved" sh -c "[ '$(act)' != move ] && [ '$(act)' != worker-stop ]"
scr 100 30 '$5.00 / $50.00 spent'
prun h96 'hz worker'
check "running: the worker account at 100% with credit room left: never waits in place there" sh -c "[ '$(act)' != wait-in-place ] && [ '$(act)' != move ]"
scr 100 30
prun h96 'hz worker'
check "running: the worker account at 100% with credits used up, nowhere to move: decision 53's waiting rules" sh -c "[ '$(act)' = wait-in-place ] || [ '$(act)' = hand-over-codex ] || [ '$(act)' = go-on ]"

# One account: the pick is decide-start, on it (G66).
setp '{"limits": {"homeStart": 95}}'
ppick c50 worker
check "one account: a start at 50% goes on it, with no config folder" sh -c "[ '$(act)' = start-claude ] && [ '$(acc)' = home ] && [ '$(field "$TMP/o.json" one_account)' = true ]"
ppick c85 worker
check "one account: 85% holds, decision 53 alone" sh -c "[ '$(act)' = hold ] && [ $(rc) = 4 ]"
two_accounts

# The per-session start (decision 58 part 3): one orca terminal create, never account select.
rm -f "$TMP/terminal-create.args"
pu start-terminal --account 'hz worker' --workspace "$WS" --title "task one" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "start-terminal: exit 0 and prints Orca's answer" sh -c "[ $r = 0 ] && grep -q term_standin '$TMP/o.json'"
check "start-terminal: the command sets the account's config folder, quoted, with the worker flags" is "$(sed -n 8p "$TMP/terminal-create.args")" "env -- CLAUDE_CONFIG_DIR='$WH' claude --model claude-opus-5-5 --effort medium --autocompact 300k --strict-mcp-config --dangerously-skip-permissions"
# Session 184: Orca puts its --plugin-dir after 'claude' only when every word before it is a
# NAME=value (JBe in Orca's app), and Claude Code 2.1.347 refuses flags after that path in a folder
# not yet trusted. So the start begins with 'env --', and nothing else in front of claude.
check "start-terminal (session 184): env -- comes first, so Orca adds no --plugin-dir ahead of the flags" sh -c "case \"\$(sed -n 8p '$TMP/terminal-create.args')\" in 'env -- CLAUDE_CONFIG_DIR='*' claude --model '*) ! grep -q -- --plugin-dir '$TMP/terminal-create.args' ;; *) exit 1 ;; esac"
check "start-terminal: in the workspace, by path" is "$(sed -n 4p "$TMP/terminal-create.args")" "path:$WS"
pu start-terminal --account home --workspace "$WS" --title "task two" > /dev/null 2>&1
check "start-terminal: the home account starts with no config folder" is "$(sed -n 8p "$TMP/terminal-create.args")" "env -- claude --model claude-opus-5-5 --effort medium --autocompact 300k --strict-mcp-config --dangerously-skip-permissions"
pu start-terminal --account nobody --workspace "$WS" --title x > /dev/null 2>&1; r=$?
check "start-terminal: an unknown account is refused" is "$r" 1
# The coordinator's handover command (KIT-64, KIT-225): printed for the coordinator to type out in
# full, so the guard reads the bind; it never runs orca itself. Effort high, --autocompact 500k,
# bypass with the coordinator's settings file, no --strict-mcp-config.
NOTE="$TMP/handoffs/2026-12-12-1900-coordinator.md"
CSTART="claude --model claude-opus-5-5 --effort high --autocompact 500k --dangerously-skip-permissions --settings $P/coordinator-settings.json"
CPROMPT="'You are the coordinator of run run_test. Pick up the handoff note $NOTE with the handoff skill, mode coordinator restart.'"
rm -f "$TMP/terminal-create.args"
pu start-terminal --account 'hz worker' --workspace "$WS" --title coordinator --coordinator --bind run_test --note "$NOTE" > "$TMP/o.txt" 2> "$TMP/e.txt"; r=$?
check "start-terminal --coordinator: exit 0, and orca is never asked (KIT-225)" sh -c "[ $r = 0 ] && [ ! -f '$TMP/terminal-create.args' ]"
check "start-terminal --coordinator: one line, the whole handover command, on the worker account" is "$(cat "$TMP/o.txt")" "orca terminal create --worktree \"path:$WS\" --title coordinator --json --command \"orca orchestration run-use --id run_test && CLAUDE_CONFIG_DIR='$WH' $CSTART $CPROMPT\""
COD_HOME="$TMP/codex-builder-home"
COD_BIN="$COD_HOME/Library/Application Support/orca/agent-runtimes/codex/0.177.4/bin/codex"
mkdir -p "${COD_BIN%/*}"
touch "$COD_BIN"; chmod +x "$COD_BIN"
HOME="$TMP/terminal-only" pu start-terminal --workspace "$WS" --title coordinator --coordinator --agent codex --bind run_test --note "$NOTE" > "$TMP/o.txt" 2> "$TMP/e.txt"; r=$?
check "a terminal copy cannot restart the coordinator" is "$r $(cat "$TMP/o.txt")" "1 "
check "restart explains why PATH is refused" has "$TMP/e.txt" "terminal copy on PATH"
HOME="$COD_HOME" pu start-terminal --workspace "$WS/../ws-one/." --title coordinator --coordinator --agent codex --bind run_test --note "$NOTE" > "$TMP/o.txt" 2> "$TMP/e.txt"; r=$?
check "KIT-648: the Codex coordinator command is printed with no terminal creation" sh -c "[ $r = 0 ] && [ ! -f '$TMP/terminal-create.args' ]"
check "the Codex handover binds locally, starts Astra at medium, and uses the same prompt" is "$(cat "$TMP/o.txt")" "orca terminal create --worktree \"path:$WS\" --title coordinator --environment local --json --command \"orca orchestration run-use --id run_test --environment local && '$COD_BIN' --dangerously-bypass-approvals-and-sandbox -m gpt-6.3-astra -c model_reasoning_effort=medium $CPROMPT\""
HOME="$COD_HOME" pu start-terminal --workspace "$WS" --title worker --agent codex > "$TMP/o.txt" 2> "$TMP/e.txt"; r=$?
check "Codex workers go through Orca, never a standalone terminal" sh -c "[ $r = 1 ] && grep -q 'worker-start' '$TMP/e.txt' && [ ! -f '$TMP/terminal-create.args' ]"
rm -f "$TMP/terminal-create.args"
HOME="$COD_HOME" pu start-terminal --account home --workspace "$WS" --title coordinator --coordinator --agent codex --bind run_test --note "$NOTE" > "$TMP/o.txt" 2> "$TMP/e.txt"; r=$?
check "the Codex handover refuses a Claude account override" sh -c '[ "$1" = 1 ] && grep -qF "omit --account for Codex" "$2" && [ ! -s "$3" ] && [ ! -f "$4" ]' _ "$r" "$TMP/e.txt" "$TMP/o.txt" "$TMP/terminal-create.args"
pu start-terminal --account 'hz worker' --workspace "$WS/../ws-one/." --title coordinator --coordinator --agent claude --bind run_test --note "$NOTE" > "$TMP/o.txt" 2> "$TMP/e.txt"; r=$?
check "KIT-648: explicit Claude prints the existing coordinator command" is "$r $(cat "$TMP/o.txt")" "0 orca terminal create --worktree \"path:$WS\" --title coordinator --json --command \"orca orchestration run-use --id run_test && CLAUDE_CONFIG_DIR='$WH' $CSTART $CPROMPT\""
mkdir -p "$WS/quoted'workspace"
for agent in claude codex; do
  for invalid in "$WS/no-workspace" "$WS/quoted'workspace"; do
    HOME="$COD_HOME" pu start-terminal --account 'hz worker' --workspace "$invalid" --title coordinator --coordinator --agent "$agent" --bind run_test --note "$NOTE" > "$TMP/o.txt" 2> "$TMP/e.txt"; r=$?
    check "KIT-648: $agent uses the shared workspace refusal for ${invalid##*/}" sh -c '[ "$1" = 1 ] && grep -qF "the workspace is not a folder" "$2" && [ ! -s "$3" ] && [ ! -f "$4" ]' _ "$r" "$TMP/e.txt" "$TMP/o.txt" "$TMP/terminal-create.args"
  done
done
pu start-terminal --account home --workspace "$WS" --title coordinator --coordinator --bind run_test --note "$NOTE" --effort high > "$TMP/o.txt" 2>&1; r=$?
check "start-terminal --coordinator: the home account starts plain claude, effort high given or not" sh -c "[ $r = 0 ] && grep -qF -- '&& $CSTART ' '$TMP/o.txt' && ! grep -q CLAUDE_CONFIG_DIR '$TMP/o.txt'"
pu start-terminal --account home --workspace "$WS" --title coordinator --coordinator --note "$NOTE" > /dev/null 2>&1; r=$?
check "start-terminal --coordinator: no --bind is refused" is "$r" 1
pu start-terminal --account home --workspace "$WS" --title coordinator --coordinator --bind 'run_x && echo' --note "$NOTE" > /dev/null 2>&1; r=$?
check "start-terminal --coordinator: a --bind that is not a plain run id is refused" is "$r" 1
pu start-terminal --account home --workspace "$WS" --title coordinator --coordinator --bind run_test > /dev/null 2>&1; r=$?
check "start-terminal --coordinator: no --note is refused" is "$r" 1
pu start-terminal --account home --workspace "$WS" --title coordinator --coordinator --bind run_test --note "$TMP/it's.md" > /dev/null 2>&1; r=$?
check "start-terminal --coordinator: a note path holding a quote is refused" is "$r" 1
pu start-terminal --account home --workspace "$WS" --title coordinator --coordinator --bind run_test --note "$TMP/a(b).md" > /dev/null 2>&1; r=$?
check "start-terminal --coordinator: a note path holding ( ) is refused" is "$r" 1
pu start-terminal --account home --workspace "$WS" --title coordinator --coordinator --bind run_test --note handoffs/x.md > /dev/null 2>&1; r=$?
check "start-terminal --coordinator: a relative note path is refused" is "$r" 1
pu start-terminal --account home --workspace "$WS" --title boss --coordinator --bind run_test --note "$NOTE" > /dev/null 2>&1; r=$?
check "start-terminal --coordinator: a title other than coordinator is refused" is "$r" 1
pu start-terminal --account home --workspace "$WS" --title "task four" --bind run_test > /dev/null 2>&1; r=$?
check "start-terminal: --bind without --coordinator is refused" is "$r" 1
rm -f "$TMP/terminal-create.args"
pu start-terminal --account home --workspace "$WS" --title coordinator --coordinator --bind run_test --note "$NOTE" --effort medium > /dev/null 2>&1; r=$?
check "start-terminal --coordinator: effort medium is refused, and orca is never asked" sh -c "[ $r = 1 ] && [ ! -f '$TMP/terminal-create.args' ]"
pu start-terminal --account 'hz worker' --workspace "$WS" --title "task three" > /dev/null 2>&1
check "start-terminal: without --coordinator the worker flags are unchanged" is "$(sed -n 8p "$TMP/terminal-create.args")" "env -- CLAUDE_CONFIG_DIR='$WH' claude --model claude-opus-5-5 --effort medium --autocompact 300k --strict-mcp-config --dangerously-skip-permissions"
rm -f "$TMP/terminal-create.args"
pu start-terminal --account home --workspace "$WS" --title coordinator --coordinator --fix-round 3 > /dev/null 2>&1; r=$?
check "start-terminal --coordinator: a worker raise option is refused with it, and orca is never asked" sh -c "[ $r = 1 ] && [ ! -f '$TMP/terminal-create.args' ]"
# KIT-530: the start's model is the worker (or coordinator) role of the models file beside the
# script, never a typed name; --model still wins. A copy of this folder with changed roles changes
# the start; a missing role or file is refused naming the file, and orca is never asked.
K530="$TMP/k530"; cp -Rp "$HERE" "$K530"
k530u() { ZEROE_AGENTIC_DIR="$P" python3 -I "$K530/2026-12-08-usage.py" "$@"; }
k530json() { python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); print(" ".join(str(d.get(k)) for k in sys.argv[2:]))' "$@"; }
k530roles() { printf '%s\n' "$1" > "$K530/2026-12-13-models.json"; }
check "KIT-530: the models file gives workers and the coordinator today's model" is "$(k530json "$HERE/2026-12-13-models.json" worker coordinator)" "claude-opus-5-5 claude-opus-5-5"
check "KIT-530: the usage script names no model" sh -c "! grep -E 'claude-(opus|sonnet|haiku)-[0-9]' '$USAGE'"
k530roles '{"worker": "claude-test-worker", "coordinator": "claude-test-coord"}'
rm -f "$TMP/terminal-create.args"
k530u start-terminal --account home --workspace "$WS" --title "task k530" > /dev/null 2>&1; r=$?
check "KIT-530: a changed worker role in a copy changes the worker's start" is "$r $(sed -n 8p "$TMP/terminal-create.args")" "0 env -- claude --model claude-test-worker --effort medium --autocompact 300k --strict-mcp-config --dangerously-skip-permissions"
k530u start-terminal --account home --workspace "$WS" --title "task k530" --model claude-opus-5-5 > /dev/null 2>&1
check "KIT-530: --model still wins over the models file" is "$(sed -n 8p "$TMP/terminal-create.args")" "env -- claude --model claude-opus-5-5 --effort medium --autocompact 300k --strict-mcp-config --dangerously-skip-permissions"
k530u start-terminal --account home --workspace "$WS" --title coordinator --coordinator --bind run_test --note "$NOTE" > "$TMP/o.txt" 2>&1
check "KIT-530: a changed coordinator role in a copy changes the coordinator's handover start" grep -qF -- "&& claude --model claude-test-coord --effort high --autocompact 500k " "$TMP/o.txt"
k530u start-effort --title "task k530" > "$TMP/k530.json" 2>/dev/null
check "KIT-530: start-effort names the worker role's model" is "$(k530json "$TMP/k530.json" model)" claude-test-worker
k530roles '{"coordinator": "claude-test-coord"}'
rm -f "$TMP/terminal-create.args"
k530u start-terminal --account home --workspace "$WS" --title "task k530" > /dev/null 2> "$TMP/e.txt"; r=$?
check "KIT-530: no worker role is refused (exit 1), naming the file and the role, and orca is never asked" sh -c "[ $r = 1 ] && grep -qF '$K530/2026-12-13-models.json' '$TMP/e.txt' && grep -qF \"'worker'\" '$TMP/e.txt' && [ ! -f '$TMP/terminal-create.args' ]"
k530u start-effort --title "task k530" > /dev/null 2> "$TMP/e.txt"; r=$?
check "KIT-530: start-effort with no worker role is refused (exit 1), naming the file" sh -c "[ $r = 1 ] && grep -qF '$K530/2026-12-13-models.json' '$TMP/e.txt'"
rm -f "$K530/2026-12-13-models.json"
k530u start-terminal --account home --workspace "$WS" --title coordinator --coordinator --bind run_test --note "$NOTE" > /dev/null 2> "$TMP/e.txt"; r=$?
check "KIT-530: a missing models file is refused (exit 1), naming the file, no traceback" sh -c "[ $r = 1 ] && grep -qF '$K530/2026-12-13-models.json' '$TMP/e.txt' && ! grep -q Traceback '$TMP/e.txt'"
k530roles '{"codex_coordinator": {"model": "codex-test-coordinator", "effort": "low"}}'
HOME="$COD_HOME" k530u start-terminal --workspace "$WS" --title coordinator --coordinator --agent codex --bind run_test --note "$NOTE" > "$TMP/o.txt" 2> "$TMP/e.txt"
check "KIT-648: the Codex coordinator reads both model and effort from its role" grep -qF -- "'$COD_BIN' --dangerously-bypass-approvals-and-sandbox -m codex-test-coordinator -c model_reasoning_effort=low " "$TMP/o.txt"
rm -rf "$K530"
# A failed `orca terminal create` is a one-line refusal, never a traceback (PR #170, fix round 1).
touch "$TMP/create-fails"
pu start-terminal --account 'hz worker' --workspace "$WS" --title "task five" > "$TMP/o.txt" 2> "$TMP/e.txt"; r=$?
check "start-terminal: a failed terminal create exits 1 with the reason, no traceback" sh -c "[ $r = 1 ] && grep -q 'usage: start-terminal: orca terminal create failed' '$TMP/e.txt' && ! grep -q Traceback '$TMP/e.txt'"
pu read-screen --account 'hz worker' --workspace "$WS" --screens "$TMP/screens3" > "$TMP/o.txt" 2> "$TMP/e.txt"; r=$?
check "read-screen: a failed terminal create exits 1 with the reason, no traceback" sh -c "[ $r = 1 ] && grep -q 'usage: read-screen: orca terminal create failed' '$TMP/e.txt' && ! grep -q Traceback '$TMP/e.txt'"
rm -f "$TMP/create-fails"
BAD="$A/bad\$home"; mkdir -p "$BAD"
setp "{\"accounts\": [{\"name\": \"home\", \"role\": \"home\"}, {\"name\": \"w\", \"role\": \"worker\", \"orcaProfileHome\": \"$BAD\"}]}"
rm -f "$TMP/terminal-create.args"
pu start-terminal --account w --workspace "$WS" --title x > /dev/null 2>&1; r=$?
check "start-terminal: a profile home holding \$ is refused, and orca is never asked" sh -c "[ $r = 1 ] && [ ! -f '$TMP/terminal-create.args' ]"
pu start-terminal --account home --workspace "$WS" --title x --effort max > /dev/null 2>&1; r=$?
check "start-terminal: an effort other than medium or high is refused" is "$r" 1

# PR #119's B1: with one account, every task title starts; the terminal gets a cleaned title
# (outside [A-Za-z0-9 ._:#()-] becomes a space, runs collapse, cut to 80), the effort line too.
setp '{"limits": {"homeStart": 95}}'
tt() {  # tt <title> [start-terminal args...]: start on the one account; $r its exit code
  rm -f "$TMP/terminal-create.args"
  pu start-terminal --workspace "$WS" --title "$1" "${@:2}" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
}
tt "Fix main: the checks failed at abc1234"
check "B1: fix-main's queue title starts on one account, unchanged" sh -c "[ $r = 0 ] && [ \"\$(sed -n 6p '$TMP/terminal-create.args')\" = 'Fix main: the checks failed at abc1234' ]"
tt "Fix main: https://github.com/o/r/actions/runs/42"
check "B1: a title holding a URL starts, its '/' made spaces" sh -c "[ $r = 0 ] && [ \"\$(sed -n 6p '$TMP/terminal-create.args')\" = 'Fix main: https: github.com o r actions runs 42' ]"
tt "Session 32: Set the kit's default worker and review effort"
check "B1: an apostrophe title starts, with a clean terminal title" sh -c "[ $r = 0 ] && [ \"\$(sed -n 6p '$TMP/terminal-create.args')\" = 'Session 32: Set the kit s default worker and review effort' ]"
check "B1: the effort line names the clean title" has "$TMP/e.txt" "effort medium for Session 32: Set the kit s default worker and review effort: "
tt "Fix round 2: Read, write / check the colours"
check "B1: a comma and slash title starts, runs collapsed" sh -c "[ $r = 0 ] && [ \"\$(sed -n 6p '$TMP/terminal-create.args')\" = 'Fix round 2: Read write check the colours' ]"
T90="Fix round 1: $(printf 'a%.0s' $(seq 1 77))"
tt "$T90"
check "B1: a 90-character title starts, cut to 80" sh -c "[ ${#T90} = 90 ] && [ $r = 0 ] && [ \"\$(sed -n 6p '$TMP/terminal-create.args' | tr -d '\n' | wc -c | tr -d ' ')\" = 80 ]"
tt "$(printf 'Fix round 1: a\n$(rm) \"x\" `y`')"
check "B1: quotes, \$, backticks and a newline never reach the terminal" sh -c "[ $r = 0 ] && [ \"\$(wc -l < '$TMP/terminal-create.args' | tr -d ' ')\" = 9 ] && [ \"\$(sed -n 6p '$TMP/terminal-create.args')\" = 'Fix round 1: a (rm) x y' ]"
tt "/// ,,, '\"\$"
check "B1: a title that cleans to nothing is refused, and orca is never asked" sh -c "[ $r = 1 ] && [ ! -f '$TMP/terminal-create.args' ] && grep -q 'nothing\\|no letter' '$TMP/e.txt'"
tt "--json title"
check "B1: a leading '-' is dropped, so Orca never reads the title as a flag" sh -c "[ $r = 0 ] && [ \"\$(sed -n 6p '$TMP/terminal-create.args')\" = 'json title' ]"
tt "- -- -"
check "B1: a title of only dashes is refused" sh -c "[ $r = 1 ] && [ ! -f '$TMP/terminal-create.args' ]"
tt "Fix round 3: Read, write / check" --files 'colours.txt' --fix-round 3
check "B1: a fix-round-3 start with a cleaned title still starts at high" sh -c "[ $r = 0 ] && grep -q -- '--effort high ' '$TMP/terminal-create.args'"
pu start-effort --files 'colours.txt' --fix-round 3 --title "Fix round 3: the kit's effort" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "N2: a retried fix-round-3 worker keeps high through start-effort, with a clean title in its line" sh -c "[ $r = 0 ] && [ '$(field "$TMP/o.json" effort)' = high ] && grep -q 'effort high for Fix round 3: the kit s effort: raised by decision 56: fix round 3' '$TMP/o.json'"
pu start-effort --title "/// ,,," > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "B1: start-effort refuses a title that cleans to nothing, printing no line" sh -c "[ $r = 1 ] && [ ! -s '$TMP/o.json' ]"
two_accounts

# read-screen (G76): a short session on the account sends /usage, reads the rendered screen, saves it.
SCR2="$TMP/screens2"
python3 -I -c 'import json,sys; print(json.dumps({"ok": True, "result": {"terminal": {"handle": "term_standin", "tail": sys.argv[1].split("\n")}}}))' \
  "$(printf ' Current session\n 61%% used\n Resets %s\n Current week (all models)\n 30%% used\n Resets %s' "$RS_TXT" "$RW_TXT")" > "$TMP/screen-answer.json"
: > "$TMP/terminal.log"
pu read-screen --account 'hz worker' --workspace "$WS" --screens "$SCR2" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "read-screen: saves a screen that parses (exit 0)" sh -c "[ $r = 0 ] && [ '$(field "$TMP/o.json" figure)' = 61.0 ] && grep -q '61% used' '$SCR2/hz worker.txt'"
check "read-screen: the session runs on the account, with no model flags" is "$(sed -n 8p "$TMP/terminal-create.args")" "env -- CLAUDE_CONFIG_DIR='$WH' claude --strict-mcp-config --dangerously-skip-permissions"
check "read-screen: sends /usage, reads the rendered screen, closes the terminal" sh -c "grep -q 'terminal send --terminal term_standin --text /usage --enter' '$TMP/terminal.log' && grep -q 'terminal read --terminal term_standin --screen' '$TMP/terminal.log' && grep -q 'terminal close --terminal term_standin' '$TMP/terminal.log'"
printf '{"ok": true, "result": {"terminal": {"handle": "term_standin", "tail": ["Do you trust the files in this folder?", "> 1. Yes, proceed"]}}}\n' > "$TMP/screen-answer.json"
rm -f "$SCR2/hz worker.txt"; : > "$TMP/terminal.log"
pu read-screen --account 'hz worker' --workspace "$WS" --screens "$SCR2" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "read-screen: a first screen on the trust question: nothing typed, not saved (exit 1), left open for the owner (G87)" sh -c "[ $r = 1 ] && [ ! -f '$SCR2/hz worker.txt' ] && ! grep -q 'terminal send' '$TMP/terminal.log' && ! grep -q 'terminal close' '$TMP/terminal.log' && grep -q 'nothing was typed' '$TMP/o.json'"
printf '{"ok": true, "result": {"terminal": {"handle": "term_standin", "tail": ["Welcome back", "> "]}}}\n' > "$TMP/screen-answer.json"
: > "$TMP/terminal.log"
pu read-screen --account 'hz worker' --workspace "$WS" --screens "$SCR2" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "read-screen: a screen with no figures is not saved (exit 1), and the terminal is still closed" sh -c "[ $r = 1 ] && [ ! -f '$SCR2/hz worker.txt' ] && grep -q 'terminal close' '$TMP/terminal.log'"
rm -f "$TMP/screen-answer.json"; : > "$TMP/terminal.log"
pu read-screen --account 'hz worker' --workspace "$WS" --screens "$SCR2" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "read-screen: a first screen it cannot read: nothing typed, the terminal closed" sh -c "[ $r = 1 ] && ! grep -q 'terminal send' '$TMP/terminal.log' && grep -q 'terminal close' '$TMP/terminal.log'"
trust false
rm -f "$TMP/terminal-create.args"; : > "$TMP/terminal.log"
pu read-screen --account 'hz worker' --workspace "$WS" --screens "$SCR2" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "read-screen: the account has not trusted the workspace: refused, no terminal opened, no key sent (G87)" sh -c "[ $r = 1 ] && [ ! -f '$TMP/terminal-create.args' ] && [ ! -s '$TMP/terminal.log' ] && grep -q 'has not trusted' '$TMP/e.txt' && grep -q 'Yes, I trust this folder' '$TMP/e.txt'"
mv "$WH/.claude.json" "$TMP/claude-json.kept"
pu read-screen --account 'hz worker' --workspace "$WS" --screens "$SCR2" > "$TMP/o.json" 2> "$TMP/e.txt"; r=$?
check "read-screen: trust that cannot be read (no .claude.json) is refused too, no terminal opened" sh -c "[ $r = 1 ] && [ ! -f '$TMP/terminal-create.args' ] && [ ! -s '$TMP/terminal.log' ]"
mv "$TMP/claude-json.kept" "$WH/.claude.json"
trust true

check "account-home: prints the worker account's config folder" is "$(pu account-home 'hz worker')" "$WH"
pu account-home nobody > /dev/null 2>&1; r=$?
check "account-home: an unknown account exits 2" is "$r" 2
# A call, not a mention: the list form Python runs, or a shell line that is not a comment.
printf '"account",[[:space:]]*"select"\n' > "$TMP/select-py.pat"
printf '^[^#]*orca account select\n' > "$TMP/select-sh.pat"
check "the kit's scripts never run orca account select" sh -c "! grep -lEf '$TMP/select-py.pat' '$HERE'/*.py | grep -q . && ! grep -lEf '$TMP/select-sh.pat' '$HERE'/*-review-pr.sh | grep -q ."
check "the pick wrote nothing in the screens folder or the account's folder" is "$(cd "$A" && find . -type f | sort | tr '\n' ' ')" "./main-claude/settings.json ./screens/hz worker.txt ./worker home/.claude.json ./worker home/settings.json "
setp "$OWNER_PROFILE"
unset ZEROE_MAIN_CLAUDE_DIR

# ================================================================ Codex alongside Claude

codex_pick_case() {
  HOME="$TMP/codex-fixture-home" ZEROE_AGENTIC_DIR="$TMP/codex-fixture-state" \
    python3 -I - "$USAGE" "$TMP/j" "$1" <<'PY'
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import runpy
import sys
from unittest.mock import patch

mod = runpy.run_path(sys.argv[1])
cases = Path(sys.argv[2])
case = sys.argv[3]
home = Path.home() / mod["ORCA_CODEX_ACCOUNTS"] / "fixture-codex/home"
home.mkdir(parents=True, exist_ok=True)
os.environ["CODEX_HOME"] = str(home)
scope = mod["pick"].__globals__
now = datetime(2026, 12, 15, 12, tzinfo=timezone.utc)
reset = now + timedelta(hours=2)
data = json.loads((cases / "c50.json").read_text())
rates = data["result"]["rateLimits"]
cx = rates["codex"]
cx["session"]["resetsAt"] = reset.isoformat()
cx["updatedAt"] = now.isoformat()
entry = {"settings": {"codex_home": str(home), "codex_model": "fixture-model"}}


if case == "tied":
    cx["session"]["usedPercent"] = 50
elif case in ("claude-limit", "both-held"):
    rates["claude"]["session"]["usedPercent"] = 90
if case in ("codex-limit", "both-held"):
    cx["session"]["usedPercent"] = 100
    cx["extraUsage"] = {"enabled": True, "spent": 0, "spendLimit": 100}
elif case == "stale":
    cx["updatedAt"] = (now - timedelta(minutes=31)).isoformat()
elif case == "past-reset":
    cx["session"]["resetsAt"] = (now - timedelta(minutes=2)).isoformat()
    cx["updatedAt"] = (now - timedelta(minutes=10)).isoformat()
elif case == "missing":
    rates["codex"] = None
elif case == "codex-only":
    rates["claude"] = None
elif case == "account-mismatch":
    os.environ["CODEX_HOME"] = str(home.with_name("another-home"))

elif case == "claude-coordinator":
    os.environ.pop("CODEX_HOME")
    entry["settings"].pop("codex_home")
elif case == "bad-model":
    entry["settings"]["codex_model"] = "--option"

def answer(_file=None, *, agent=None):
    if agent is None:
        return data
    assert agent == "codex"
    active = "other" if case == "switched" else "fixture-codex"
    return {"result": {"activeAccountId": active, "accounts": [{"id": active}]}}

with patch.dict(scope, raw_answer=answer):
    reading = mod["read_usage"](allow_codex_only=True, now=now)
    result = mod["pick"](reading, "worker", ["app.py"], workspace=str(home),
                         now=now, running=3 if case == "cap" else None, max_workers=3,
                         state_error="missing run state" if case == "pace" else None, run=(entry, None), live=True)
    if case in ("tied", "codex-limit", "missing", "stale", "past-reset", "switched", "bad-model", "account-mismatch"):
        assert result["action"] == "start-claude" and result["provider"] == "claude", result
    if case in ("headroom", "claude-limit", "codex-only", "claude-coordinator"):
        assert result["action"] == "start-codex" and result["provider"] == "codex", result
        assert result["account"] == "fixture-codex" and result["config_dir"] == str(home), result
        assert result["model"] == "fixture-model", result
    if case in ("both-held", "cap", "pace"):
        assert result["action"] == "hold", result
    if case in ("codex-limit", "both-held"):
        assert not reading["codex"]["extra_usage"]["credits_usable"]
        assert result["next_check"] == (reset + timedelta(minutes=1)).strftime("%Y-%m-%dT%H:%M:%SZ"), result
        assert mod["decide_running_codex"](reading)[0] == "worker-stop"
    if case in ("stale", "past-reset"):
        row = result["accounts"][-1]
        assert row["state"] == "unreadable" and row["session"] == 10 and "session" in row["stale"], result
        assert mod["codex_start_limit"](reading["codex"]) == 0
    if case == "missing":
        assert any(item["id"].startswith("usage:codex-reading:") for item in mod["needs_you"](reading)[0])
PY
}
for case in tied headroom claude-limit codex-limit both-held stale past-reset missing codex-only claude-coordinator switched bad-model account-mismatch pace cap; do
  check "Orca Codex account pick: $case" codex_pick_case "$case"
done

# ================================================================ it only reads

check "the run's state is the one the test wrote" is "$(cat "$RD/state.json")" "$EMPTY_STATE"
rm -f "$RD/state.json"

check "the usage script wrote nothing in the state folder but the test's profile" is "$(cd "$ZEROE_AGENTIC_DIR" && find . -type f | sort | tr '\n' ' ')" "./profile.json "
check "the stand-in orca was asked only account list" sh -c "! grep -v '^orca account list --json$' '$TMP/orca.log'"
check "the limits are named values in one place" sh -c "grep -q '^START_LIMIT = 85' '$USAGE' && grep -q '^HANDOVER_FROM = 95' '$USAGE' && grep -q '^FULL = 100' '$USAGE'"
check "Codex's start limit is a named value; the credit reserve comes from the profile (KIT-27)" sh -c "grep -q '^CODEX_START_LIMIT = 95 ' '$USAGE' && ! grep -q '^CREDIT_RESERVE = ' '$USAGE' && grep -q 'credits.reserveUsd' '$USAGE'"
check "the profile reader's limits are named values in one place" sh -c "grep -q '^HOME_START_MAX = 95' '$PROFILE' && grep -q '^PACE_FROM_MAX = 85' '$PROFILE'"

echo
echo "usage: $passed passed, $fails wrong"
if [ "$fails" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$fails check(s) wrong."; exit 1
