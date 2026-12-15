#!/bin/bash
# Test for the plan task "Mac-wide limits, a pause switch and a merge freeze" (KIT-147): the state
# helper's start-check and ready under the owner's Mac-wide cap and the memory floor, counted
# across two runs with a running review as load; pause and unpause; a release freeze stacked on a
# main-red freeze; and a frozen pull request that waits, then is let through once the freeze clears.
# Prints one line per check:  OK|WRONG | check.  Exits 1 if any check is wrong.
#
#   skills/coordinate/2026-12-12-test-mac-limits.sh
#
# Everything happens in one mktemp folder, deleted at the end: two made-up runs under a temporary
# ZEROE_AGENTIC_DIR, a small local git repo with an "origin/main", and stand-in gh, orca and
# memory_pressure commands first on PATH. No network, no real GitHub, no real Orca run, and the
# Mac's real memory is never read. Runs on macOS and on ubuntu-latest.

HERE=$(cd "$(dirname "$0")" && pwd -P)
STATE_PY="$HERE/2026-12-06-round-state.py"
PRECHECK="$HERE/2026-12-06-precheck.sh"
RUN_A=run_maca01
RUN_B=run_macb01
REPO_A=Example/demo-a
REPO_B=Example/demo-b
PR_A=https://github.com/Example/demo-a/pull/7
RUNURL=https://github.com/Example/demo-a/actions/runs/4242
SHA_RED=1111111111111111111111111111111111111111
SHA_GREEN=2222222222222222222222222222222222222222

export GIT_AUTHOR_NAME=Example GIT_AUTHOR_EMAIL=example@example.invalid
export GIT_COMMITTER_NAME=Example GIT_COMMITTER_EMAIL=example@example.invalid
export GIT_CONFIG_NOSYSTEM=1

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-mac-limits-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)
export ZEROE_AGENTIC_DIR="$TMP/state"
export STUB_DIR="$TMP/stub"
mkdir -p "$TMP/no-plugin" "$TMP/bin" "$STUB_DIR" "$ZEROE_AGENTIC_DIR"
export CLAUDE_PLUGIN_ROOT="$TMP/no-plugin"

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
has() { grep -qF -- "$2" "$1"; }
hasnt() { ! grep -qF -- "$2" "$1"; }
is() { [ "$1" = "$2" ]; }
rs() { python3 -I "$STATE_PY" "$@"; }
jget() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2], {}, {"d": d}))' "$@"; }
precheck() { bash "$PRECHECK" "$1" > "$TMP/pre.out" 2> "$TMP/pre.err"; echo $?; }
memory() { printf '%s\n' "$1" > "$STUB_DIR/free-memory"; }
settings() { printf '%s\n' "$1" > "$ZEROE_AGENTIC_DIR/settings.json"; }
runs() { printf '%s\n' "$1" > "$STUB_DIR/run-list.json"; }
run_json() {  # conclusion sha
  printf '[{"databaseId":4242,"status":"completed","conclusion":"%s","headSha":"%s","url":"%s","workflowName":"Checks"}]' \
    "$1" "$2" "$RUNURL"
}

# ---------------------------------------------------------------- the stand-in commands
cat > "$TMP/bin/gh" <<'__GH__'
#!/bin/bash
S="${STUB_DIR:?}"
printf 'gh %s\n' "$*" >> "$S/gh.log"
case "$1 $2" in
  "run list") cat "$S/run-list.json" ;;
  "pr view") [ -f "$S/pr.json" ] || { echo "no pull requests found" >&2; exit 1; }; cat "$S/pr.json" ;;
  "pr checks") echo "no checks reported on the branch" >&2; exit 1 ;;
  *) echo "stand-in gh: not handled: $*" >&2; exit 1 ;;
esac
__GH__
cat > "$TMP/bin/orca" <<'__ORCA__'
#!/bin/bash
case "$1 $2" in
  "orchestration inbox") echo '{"ok":true,"result":{"messages":[],"count":0}}' ;;
  *) echo "stand-in orca: not handled: $*" >&2; exit 1 ;;
esac
__ORCA__
# Stand-in memory_pressure: prints $STUB_DIR/free-memory's percentage, or fails when it says "fail".
cat > "$TMP/bin/memory_pressure" <<'__MP__'
#!/bin/sh
printf 'memory_pressure %s\n' "$*" >> "$STUB_DIR/mp.log"
pct=$(cat "$STUB_DIR/free-memory" 2>/dev/null || echo 60)
[ "$pct" = fail ] && { echo "memory_pressure: cannot read" >&2; exit 1; }
echo "The system has 8589934592 (524288 pages with a page size of 16384)."
echo "System-wide memory free percentage: ${pct}%"
__MP__
chmod +x "$TMP/bin/gh" "$TMP/bin/orca" "$TMP/bin/memory_pressure"
export PATH="$TMP/bin:$PATH"

R="$TMP/repo"
git -C "$TMP" init -q repo
printf 'a\n' > "$R/a.txt"; printf 'b\n' > "$R/b.txt"; printf 'c\n' > "$R/c.txt"
git -C "$R" add a.txt b.txt c.txt && git -C "$R" commit -q -m "Three files"
git -C "$R" update-ref refs/remotes/origin/main HEAD
runs '[]'

# ---------------------------------------------------------------- set up two runs
for f in "$PRECHECK" "$0"; do check "bash -n $(basename "$f")" bash -n "$f"; done
check "init run A" rs init "$RUN_A" --repo "$REPO_A" --repo-path "$R" --max-workers 3
check "init run B" rs init "$RUN_B" --repo "$REPO_B" --repo-path "$R" --max-workers 3
QA="$ZEROE_AGENTIC_DIR/coordinator/$RUN_A/queue"
QB="$ZEROE_AGENTIC_DIR/coordinator/$RUN_B/queue"
printf -- '---\ntitle: Task one\nfiles: a.txt\nbranch: demo/task-one\n---\nChange a.txt.\n\nCheck it yourself: test -s a.txt\n' > "$QA/001-one.md"
printf -- '---\ntitle: Task two\nfiles: b.txt\nbranch: demo/task-two\n---\nChange b.txt.\n\nCheck it yourself: test -s b.txt\n' > "$QA/002-two.md"
check "init sets no pause" bash -c "! python3 -I '$STATE_PY' get '$RUN_A' settings.paused"

# ---------------------------------------------------------------- no settings: disjoint tasks
memory 60
rs start-check "$RUN_A" > "$TMP/sc.out" 2>&1; rc=$?
check "no settings, 60% free: start-check exit 0" is "$rc" 0
check "start-check prints one line" is "$(wc -l < "$TMP/sc.out" | tr -d ' ')" 1
check "start-check says no cap is set" has "$TMP/sc.out" "no cap set"
check "start-check reads memory_pressure -Q" has "$STUB_DIR/mp.log" "memory_pressure -Q"
rs ready "$RUN_A" --live 0 > "$TMP/ready.json" 2>&1
check "ready, two tasks, 3 run slots: starts both disjoint tasks" is "$(jget "$TMP/ready.json" 'len(d["start"])')" 2
check "ready keeps the run's own slots" is "$(jget "$TMP/ready.json" 'd["slots"]')" 3
check "ready has room under the Mac limit" is "$(jget "$TMP/ready.json" 'd["mac_slots"]')" 3
check "ready gives the Mac line" has "$TMP/ready.json" "within Mac limits"

# ---------------------------------------------------------------- below the memory floor
memory 15
rs start-check "$RUN_A" > "$TMP/sc.out" 2>&1; rc=$?
check "15% free, floor 20: start-check exit 3" is "$rc" 3
check "below the floor: one plain line" has "$TMP/sc.out" "free memory is 15%, below the floor of 20%"
rs ready "$RUN_A" --live 0 > "$TMP/ready.json" 2>&1
check "below the floor: ready starts nothing" is "$(jget "$TMP/ready.json" 'len(d["start"])')" 0
check "below the floor: each task skipped with the reason" is "$(jget "$TMP/ready.json" 'sum("below the floor" in s["reason"] for s in d["skipped"])')" 2
check "below the floor: precheck quiet (exit 1)" is "$(precheck "$RUN_A")" 1
check "below the floor: precheck says why on stderr" has "$TMP/pre.err" "below the floor of 20%"
settings '{"memory_floor_percent": 10}'
rs start-check "$RUN_A" >/dev/null 2>&1; rc=$?
check "the owner's floor of 10: 15% free may start" is "$rc" 0
settings '{"memory_floor_percent": 0}'
memory fail
rs start-check "$RUN_A" > "$TMP/sc.out" 2>&1; rc=$?
check "floor 0 switches the memory check off (memory not even read)" is "$rc" 0
check "floor 0: says the floor is off" has "$TMP/sc.out" "memory floor is off"
settings '{}'
rs start-check "$RUN_A" > "$TMP/sc.out" 2>&1; rc=$?
check "memory cannot be read: no start (exit 3)" is "$rc" 3
check "memory cannot be read: says so" has "$TMP/sc.out" "free memory cannot be read"
settings '{"mac_max_workers": "two"}'
memory 60
rs start-check "$RUN_A" > "$TMP/sc.out" 2>&1; rc=$?
check "a cap that is not a number: no start (exit 3)" is "$rc" 3
check "a cap that is not a number: names the key" has "$TMP/sc.out" "mac_max_workers"
settings 'not json'
rs start-check "$RUN_A" >/dev/null 2>&1; rc=$?
check "settings.json not JSON: no start (exit 3)" is "$rc" 3

# ---------------------------------------------------------------- two runs over the owner's cap
settings '{"mac_max_workers": 2}'
rs record-worker "$RUN_B" --agent claude --dispatch ctx_b1 --task task_b1 --branch demo/b1 --worktree "$TMP/ws-b1" >/dev/null 2>&1
rs start-check "$RUN_A" > "$TMP/sc.out" 2>&1; rc=$?
check "cap 2, one worker in run B: run A may start" is "$rc" 0
check "start-check counts run B's worker" has "$TMP/sc.out" "1 worker(s) and 0 review(s)"
rs ready "$RUN_A" --live 0 > "$TMP/ready.json"
check "cap 2 with one elsewhere leaves one slot" is "$(jget "$TMP/ready.json" 'len(d["start"])')" 1
mkdir -p "$ZEROE_AGENTIC_DIR/review.lock"
printf '%s %s tok\n' "$$" "$(date +%s)" > "$ZEROE_AGENTIC_DIR/review.lock/owner"
rs start-check "$RUN_A" > "$TMP/sc.out" 2>&1; rc=$?
check "cap 2, a worker in run B and a running review: run A may not start (exit 3)" is "$rc" 3
check "over the cap: one plain line naming the cap" has "$TMP/sc.out" "1 worker(s) and 1 review(s) run on this Mac, at the owner's cap of 2"
rs ready "$RUN_A" --live 0 > "$TMP/ready.json" 2>&1
check "over the cap: ready starts nothing in run A" is "$(jget "$TMP/ready.json" 'len(d["start"])')" 0
check "over the cap: precheck quiet for run A" is "$(precheck "$RUN_A")" 1
other="$ZEROE_AGENTIC_DIR/review-$RUN_B-15.lock"
mkdir "$other"
printf '%s %s tok\n' "$$" "$(date +%s)" > "$other/owner"
rs start-check "$RUN_A" > "$TMP/sc.out" 2>&1
check "count both a per-PR review and an older shared review" has "$TMP/sc.out" "2 review(s)"
rm -f "$other/owner"; rmdir "$other"
printf '999999 %s tok\n' "$(date +%s)" > "$ZEROE_AGENTIC_DIR/review.lock/owner"
rs start-check "$RUN_A" >/dev/null 2>&1; rc=$?
check "a review lock whose pid no longer runs is no load" is "$rc" 0
printf '%s %s tok\n' "$$" "$(( $(date +%s) - 8000 ))" > "$ZEROE_AGENTIC_DIR/review.lock/owner"
rs start-check "$RUN_A" >/dev/null 2>&1; rc=$?
check "a review lock older than two hours is no load" is "$rc" 0
rm -rf "$ZEROE_AGENTIC_DIR/review.lock"
rs record-worker "$RUN_B" --agent claude --dispatch ctx_b2 --task task_b2 --branch demo/b2 --worktree "$TMP/ws-b2" >/dev/null 2>&1
rs start-check "$RUN_A" > "$TMP/sc.out" 2>&1; rc=$?
check "cap 2, two workers in run B: run A may not start" is "$rc" 3
rs set-worker "$RUN_B" ctx_b2 status=done >/dev/null 2>&1
rs start-check "$RUN_A" >/dev/null 2>&1; rc=$?
check "a done worker is no load: run A may start again" is "$rc" 0
settings '{}'

# ---------------------------------------------------------------- pause and start the loop
rs pause "$RUN_A" > "$TMP/p.out" 2>&1; rc=$?
check "pause: exit 0" is "$rc" 0
check "pause sets settings.paused.by" is "$(rs get "$RUN_A" settings.paused.by)" owner
check "pause says nothing new starts" has "$TMP/p.out" "nothing new starts"
rs pause "$RUN_A" > "$TMP/p.out" 2>&1; rc=$?
check "pause again: exit 0, already paused" is "$rc" 0
check "pause again: says so" has "$TMP/p.out" "already paused"
rs start-check "$RUN_A" > "$TMP/sc.out" 2>&1; rc=$?
check "paused: start-check exit 3" is "$rc" 3
check "paused: the line says how to go on" has "$TMP/sc.out" "Say \"start the loop\""
rs ready "$RUN_A" --live 0 > "$TMP/ready.json" 2>&1
check "paused: ready starts nothing" is "$(jget "$TMP/ready.json" 'len(d["start"])')" 0
check "paused: each task skipped as paused" is "$(jget "$TMP/ready.json" 'sum("paused" in s["reason"] for s in d["skipped"])')" 2
check "paused: precheck quiet with two tasks queued" is "$(precheck "$RUN_A")" 1
rs start-check "$RUN_B" >/dev/null 2>&1; rc=$?
check "paused run A does not pause run B" is "$rc" 0
rs record-worker "$RUN_A" --agent claude --dispatch ctx_a1 --task task_a1 --branch demo/a1 --worktree "$TMP/ws-a1" --pr "$PR_A" >/dev/null 2>&1
rs set-worker "$RUN_A" ctx_a1 status=done >/dev/null 2>&1; rc=$?
check "paused: a running worker still reports done" is "$rc" 0
rs set-pr "$RUN_A" "$PR_A" status=waiting-checks >/dev/null 2>&1; rc=$?
check "paused: its pull request is still tracked for review" is "$rc" 0
rs unpause "$RUN_A" > "$TMP/p.out" 2>&1; rc=$?
check "unpause (start the loop): exit 0" is "$rc" 0
check "unpause clears settings.paused" bash -c "! python3 -I '$STATE_PY' get '$RUN_A' settings.paused"
rs unpause "$RUN_A" > "$TMP/p.out" 2>&1; rc=$?
check "unpause when not paused: exit 0, says so" has "$TMP/p.out" "not paused"
rs ready "$RUN_A" --live 0 > "$TMP/ready.json" 2>&1
check "started again: ready starts both" is "$(jget "$TMP/ready.json" 'len(d["start"])')" 2
rs pause "$RUN_A" --by "Not Ok" >/dev/null 2>&1; rc=$?
check "pause refuses a --by that is not a short name (exit 2)" is "$rc" 2

# ---------------------------------------------------------------- the release freeze, stacked
rs freeze "$RUN_A" --by release > "$TMP/fr.out" 2>&1; rc=$?
check "freeze --by release with no URL: exit 0" is "$rc" 0
check "release freeze set" is "$(rs get "$RUN_A" settings.freeze_merges.by)" release
rs freeze "$RUN_A" --by release > "$TMP/fr.out" 2>&1; rc=$?
check "freeze --by release again: exit 0, no change" has "$TMP/fr.out" "already frozen by release"
rs freeze "$RUN_A" --by release2 --url https://evil.example/x >/dev/null 2>&1; rc=$?
check "freeze refuses a URL that is not the repo's run or pull request (exit 2)" is "$rc" 2
rs freeze "$RUN_A" --by main-red >/dev/null 2>&1; rc=$?
check "main-red still needs --url and --sha (exit 2)" is "$rc" 2
rs freeze "$RUN_A" --by main-red --url "$RUNURL" --sha "$SHA_RED" > "$TMP/fr.out" 2>&1; rc=$?
check "main-red stacks on the release freeze: exit 0" is "$rc" 0
check "both held: release first, main-red in also" is "$(rs get "$RUN_A" settings.freeze_merges | python3 -I -c 'import json,sys; f=json.load(sys.stdin); print(f["by"], ",".join(h["by"] for h in f["also"]))')" "release main-red"
rs freeze-check "$RUN_A" "$PR_A" > "$TMP/fc.out" 2>&1; rc=$?
check "both held: freeze-check exit 3" is "$rc" 3
check "both held: freeze-check names release" has "$TMP/fc.out" "frozen by release since"
check "both held: freeze-check names main-red" has "$TMP/fc.out" "and by main-red since"
# A green main lifts only main-red; it never clears the release's freeze.
runs "$(run_json success "$SHA_GREEN")"
check "green, main-red and release held: precheck wakes a round to lift main-red" is "$(precheck "$RUN_A")" 0
check "the precheck asks to lift the main-red freeze" has "$TMP/pre.out" "lift the main-red freeze"
rs unfreeze "$RUN_A" --by main-red > "$TMP/uf.out" 2>&1; rc=$?
check "unfreeze --by main-red: exit 0" is "$rc" 0
check "main-red cleared: release stays" is "$(rs get "$RUN_A" settings.freeze_merges.by)" release
check "main-red cleared: says release still holds" has "$TMP/uf.out" "Merges stay frozen by release"
check "main-red cleared: no also left" bash -c "! python3 -I '$STATE_PY' get '$RUN_A' settings.freeze_merges.also"
check "green, release held: precheck gives no main reason" bash -c "bash '$PRECHECK' '$RUN_A' 2>/dev/null | grep -q 'main is' && exit 1 || exit 0"
rs unfreeze "$RUN_A" --by main-red > "$TMP/uf.out" 2>&1; rc=$?
check "a green main cannot clear the release freeze (exit 3)" is "$rc" 3
check "the refusal names release" has "$TMP/uf.out" "frozen by release, not main-red"
check "release freeze stays" is "$(rs get "$RUN_A" settings.freeze_merges.by)" release
# The other order: main-red first, release second; release cleared leaves main-red; both cleared = unfrozen.
rs freeze "$RUN_A" --by main-red --url "$RUNURL" --sha "$SHA_RED" >/dev/null 2>&1
rs unfreeze "$RUN_A" --by release > "$TMP/uf.out" 2>&1; rc=$?
check "release cleared: exit 0" is "$rc" 0
check "release cleared: main-red is promoted and stays" is "$(rs get "$RUN_A" settings.freeze_merges.by)" main-red
rs unfreeze "$RUN_A" --by main-red >/dev/null 2>&1
check "both cleared: merges are not frozen" bash -c "! python3 -I '$STATE_PY' get '$RUN_A' settings.freeze_merges"

# ---------------------------------------------------------------- a frozen run merges nothing, then merges
runs '[]'
rs freeze "$RUN_A" --by release --url "$PR_A" >/dev/null 2>&1; rc=$?
check "freeze --by release may name a pull request of the repo" is "$rc" 0
rs set-pr "$RUN_A" "$PR_A" status=frozen >/dev/null 2>&1
rs freeze-check "$RUN_A" "$PR_A" >/dev/null 2>&1; rc=$?
check "frozen run: freeze-check holds the passing pull request (exit 3)" is "$rc" 3
rs parked "$RUN_A" > "$TMP/parked.out" 2>&1
check "frozen run: the passing pull request waits marked frozen" has "$TMP/parked.out" '"status": "frozen"'
: > "$STUB_DIR/gh.log"
rs unpause "$RUN_A" >/dev/null 2>&1
mv "$QA"/*.md "$TMP/" 2>/dev/null
check "frozen run: precheck does not wake a round for it" is "$(precheck "$RUN_A")" 1
rs unfreeze "$RUN_A" --by release >/dev/null 2>&1
rs freeze-check "$RUN_A" "$PR_A" >/dev/null 2>&1; rc=$?
check "freeze cleared: freeze-check lets it merge (exit 0)" is "$rc" 0
check "freeze cleared: the first precheck wakes a round to merge it" is "$(precheck "$RUN_A")" 0
check "freeze cleared: the precheck names the frozen pull request" has "$TMP/pre.out" "$PR_A waits frozen, and merges are no longer frozen"

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; else echo "$fails check(s) WRONG."; fi
[ "$fails" -eq 0 ]
