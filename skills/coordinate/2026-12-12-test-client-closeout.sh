#!/bin/bash
# Test for 2026-12-12-client-closeout.py (KIT-220): close out a stand-in client project.
# Prints one line per check:  OK|WRONG | check.  Exits 1 if any check is wrong.
#
#   skills/coordinate/2026-12-12-test-client-closeout.sh
#
# Stand-ins only: a stand-in HOME in a mktemp folder deleted at the end, holding two runs (a client
# run and an internal one whose names look alike), their clones and git worktrees, state folders with
# review and scratch folders, transcripts in two accounts' config folders, and links pointing out of
# the roots. HOME, ZEROE_AGENTIC_DIR and CLAUDE_CONFIG_DIR point only into it, so no removal can reach
# a real folder.

HERE=$(cd "$(dirname "$0")" && pwd -P)
CLOSE="$HERE/2026-12-12-client-closeout.py"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-closeout-test.XXXXXX") || exit 1
TMP=$(cd "$TMP" && pwd -P)
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT

export HOME="$TMP/standin-h" ZEROE_AGENTIC_DIR="$TMP/standin-h/.zeroe-agentic"
unset CLAUDE_CONFIG_DIR
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=standin GIT_AUTHOR_EMAIL=standin@example.invalid \
  GIT_COMMITTER_NAME=standin GIT_COMMITTER_EMAIL=standin@example.invalid
ZA="$ZEROE_AGENTIC_DIR"
mkdir -p "$HOME/code" "$HOME/orca/workspaces/proj-a" "$HOME/orca/workspaces/proj-a-two" \
  "$ZA/coordinator" "$ZA/ledger" "$HOME/.claude/projects" "$HOME/profiles/w/projects" "$TMP/outside"

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
is() { [ "$1" = "$2" ]; }
has() { grep -qF -- "$2" "$1"; }
hasnt() { ! grep -qF -- "$2" "$1"; }
gone() { [ ! -e "$1" ] && [ ! -L "$1" ]; }
enc() { printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }
tree_sum() { (cd "$1" && find . -print0 | LC_ALL=C sort -z | xargs -0 ls -ld | awk '{print $1, $5, $NF}' | shasum | cut -d ' ' -f 1); }

mirror() {  # mirror <clone> <name>: a stand-in remote (a bare folder) the clone pushes main to and fetches, so remote-tracking refs exist
  git init -q --bare "$TMP/remotes/$2.git" 2>/dev/null || { mkdir -p "$TMP/remotes"; git init -q --bare "$TMP/remotes/$2.git"; }
  git -C "$1" remote add mirror "$TMP/remotes/$2.git"
  git -C "$1" push -q mirror main && git -C "$1" fetch -q mirror
}

# --- Two projects: A is a client's; B is internal and its paths start with A's (proj-a-two). ---
A="$HOME/code/proj-a"; B="$HOME/code/proj-a-two"
for r in "$A" "$B"; do
  git init -q -b main "$r"
  mkdir -p "$r/docs"
  printf '%s\n' '# Stand-in project' > "$r/README.md"
done
printf '%s\n' '# Working rules' 'Client: Stand-in Client Co' > "$A/CLAUDE.md"
printf '%s\n' '# Stand-in PRD' 'Client: Stand-in Client Co' 'Client data: stand-in rows' > "$A/docs/prd.md"
printf '%s\n' '# Working rules' 'Client: internal' > "$B/CLAUDE.md"
printf '%s\n' '# Stand-in PRD' 'Client: <<CLIENT NAME, or "internal">>' > "$B/docs/prd.md"
for r in "$A" "$B"; do git -C "$r" add -A && git -C "$r" commit -q -m "Stand-in start"; done
git -C "$A" remote add origin https://github.com/standin/proj-a.git
git -C "$B" remote add origin https://github.com/standin/proj-a-two.git
mirror "$A" proj-a; mirror "$B" proj-a-two
WA1="$HOME/orca/workspaces/proj-a/session-01"; WA2="$HOME/orca/workspaces/proj-a/session-02"
WA3="$HOME/orca/workspaces/proj-a/session-03"; WB1="$HOME/orca/workspaces/proj-a-two/session-01"
git -C "$A" worktree add -q -b session-01 "$WA1"
git -C "$A" worktree add -q -b session-02 "$WA2"
git -C "$A" worktree add -q -b session-03 "$WA3"
git -C "$B" worktree add -q -b session-01 "$WB1"
printf '%s\n' 'stand-in client work' > "$WA3/untracked-notes.txt"   # makes git worktree remove refuse
# A recorded workspace that is a link out of the workspaces root: never followed.
mkdir -p "$TMP/outside/ws"; printf '%s\n' 'outside' > "$TMP/outside/ws/keep.txt"
ln -s "$TMP/outside/ws" "$HOME/orca/workspaces/proj-a/session-04"
WA4="$HOME/orca/workspaces/proj-a/session-04"

state() {  # state <run> <repo> <repo_path> <worker json>
  mkdir -p "$ZA/coordinator/$1"
  printf '{"version":1,"run_id":"%s","repo":"%s","repo_path":"%s","settings":{"workspaces_root":"%s"},"workers":%s,"prs":{}}\n' \
    "$1" "$2" "$3" "$HOME/orca/workspaces" "$4" > "$ZA/coordinator/$1/state.json"
}
state run_a standin/proj-a "$A" \
  "{\"d1\":{\"worktree\":\"$WA1\",\"branch\":\"session-01\"},\"d2\":{\"worktree\":\"$WA2\",\"branch\":\"session-02\"},\"d3\":{\"worktree\":\"$WA3\",\"branch\":\"session-03\"},\"d4\":{\"worktree\":\"$WA4\",\"branch\":\"session-04\"}}"
state run_b standin/proj-a-two "$B" "{\"d1\":{\"worktree\":\"$WB1\",\"branch\":\"session-01\"}}"
for run in run_a run_b; do
  S="$ZA/coordinator/$run"
  mkdir -p "$S/reviews/pr-1-x" "$S/checks/task-1" "$S/trial/t1" "$S/rounds" "$S/outbox" "$S/queue/started"
  printf '%s\n' "review of $run" > "$S/reviews/pr-1-x/report.md"
  printf '%s\n' "check output of $run" > "$S/checks/task-1/out.txt"
  printf '%s\n' "trial merge of $run" > "$S/trial/t1/log.txt"
  printf '%s\n' "round of $run" > "$S/rounds/r1.md"
  printf '%s\n' "message of $run" > "$S/outbox/m.md"
  printf '%s\n' "decisions of $run" > "$S/decisions.md"
done
# Links out of the roots in run A's state folder: one as a child, one inside its review folders.
mkdir -p "$TMP/outside/target"; printf '%s\n' 'not the run' > "$TMP/outside/target/secret.txt"
ln -s "$TMP/outside/target" "$ZA/coordinator/run_a/linkout"
ln -s "$TMP/outside/target" "$ZA/coordinator/run_a/reviews/escape"
printf '%s\n' '{"reservations":{}}' > "$ZA/ledger/standin-proj-a.json"
printf '%s\n' '{"reservations":{}}' > "$ZA/ledger/standin-proj-a-two.json"
printf '{"accounts":[{"name":"main","role":"home"},{"name":"work","role":"worker","orcaProfileHome":"%s"}]}\n' \
  "$HOME/profiles/w" > "$ZA/profile.json"

# Transcripts: A's in both accounts' config folders, B's beside them with look-alike names.
tr() {  # tr <config dir> <folder name> <cwd>
  mkdir -p "$1/projects/$2"
  printf '{"type":"user","cwd":"%s","message":"stand-in client content"}\n' "$3" > "$1/projects/$2/s.jsonl"
}
tr "$HOME/.claude" "$(enc "$A")" "$A"
tr "$HOME/profiles/w" "$(enc "$WA1")" "$WA1"
tr "$HOME/profiles/w" "$(enc "$A")-docs" "$A/docs"
tr "$HOME/.claude" "$(enc "$B")" "$B"
tr "$HOME/profiles/w" "$(enc "$WB1")" "$WB1"
tr "$HOME/.claude" "unrelated-project" "$HOME/code/unrelated"
mkdir -p "$TMP/outside/tr"; printf '%s\n' 'outside transcript' > "$TMP/outside/tr/s.jsonl"
ln -s "$TMP/outside/tr" "$HOME/.claude/projects/$(enc "$A")-evil"

B_SUM=$(tree_sum "$B"); WB_SUM=$(tree_sum "$WB1"); SB_SUM=$(tree_sum "$ZA/coordinator/run_b")
OUT_SUM=$(tree_sum "$TMP/outside")

# --- 1. An internal project is skipped, and nothing is written. ---
python3 -I "$CLOSE" list run_b --no-retention-terms > "$TMP/b.out" 2>&1; rc=$?
check "internal project: exit 4" is "$rc" 4
check "internal project: says skip" has "$TMP/b.out" '"kind": "internal"'
check "internal project: no list file" gone "$ZA/closeouts/run_b.json"

# --- 2. The contract comes first. ---
python3 -I "$CLOSE" list run_a > "$TMP/nc.out" 2>&1; rc=$?
check "no contract answer: refused (exit 2)" is "$rc" 2
check "no contract answer: no list file" gone "$ZA/closeouts/run_a.json"

# --- 3. The list: every copy of run A, none of run B, no link followed. ---
python3 -I "$CLOSE" list run_a --contract "stand-in contract, clause 9" --keep "$A" > "$TMP/l1.out" 2> "$TMP/l1.err"; rc=$?
check "list: exit 0" is "$rc" 0
L="$ZA/closeouts/run_a.json"
check "list: written to the closeouts folder" test -f "$L"
inlist() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if sys.argv[2] in [e["path"] for e in d["entries"]] else 1)' "$L" "$1"; }
for p in "$WA1" "$WA2" "$WA3" "$HOME/.claude/projects/$(enc "$A")" "$HOME/profiles/w/projects/$(enc "$WA1")" \
         "$HOME/profiles/w/projects/$(enc "$A")-docs" "$ZA/coordinator/run_a/reviews" "$ZA/coordinator/run_a/checks" \
         "$ZA/coordinator/run_a/trial" "$ZA/coordinator/run_a/rounds" "$ZA/coordinator/run_a/outbox" \
         "$ZA/coordinator/run_a/queue" "$ZA/coordinator/run_a/decisions.md" "$ZA/coordinator/run_a/state.json" \
         "$ZA/coordinator/run_a/linkout" "$ZA/ledger/standin-proj-a.json"; do
  check "list names ${p#$TMP/}" inlist "$p"
done
check "list: each line has a path, a size and a reason" grep -qE "^$WA1	[0-9.]+ (B|KB|MB)	a worktree of this run" "$TMP/l1.out"
check "list: review folders say why" grep -qF "review folders of this run" "$TMP/l1.out"
check "list: scratch folders say why" grep -qF "scratch folder of this run" "$TMP/l1.out"
for p in "$B" "$WB1" "run_b" "standin-proj-a-two" "$(enc "$B")" "$(enc "$WB1")" "unrelated-project"; do
  check "list names nothing of the other run: ${p#$TMP/}" hasnt "$L" "$p"
done
check "list: the clone the contract keeps is left off" python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if [k for k in d["retention"]["kept"] if k["path"]==sys.argv[2]] and sys.argv[2] not in [e["path"] for e in d["entries"]] else 1)' "$L" "$A"
check "list: the contract is recorded" has "$L" "stand-in contract, clause 9"
check "list: a recorded workspace that is a link is not listed" python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if sys.argv[2] in [h["path"] for h in d["held"]] and sys.argv[2] not in [e["path"] for e in d["entries"]] else 1)' "$L" "$WA4"
check "list: the transcript link out of the roots is not listed" python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if sys.argv[2] not in [e["path"] for e in d["entries"]] else 1)' "$L" "$HOME/.claude/projects/$(enc "$A")-evil"
check "list: no path outside the roots" hasnt "$L" "$TMP/outside"
check "list: the client's name is not printed" hasnt "$TMP/l1.out" "Stand-in Client Co"
check "list: a yes digest is printed" grep -qE '^Yes digest: [0-9a-f]{64}$' "$TMP/l1.out"
check "list: links out of the roots are unchanged" is "$(tree_sum "$TMP/outside")" "$OUT_SUM"
DIGEST=$(sed -n 's/^Yes digest: //p' "$TMP/l1.out")
check "the yes digest is the list file's sha256" is "$DIGEST" "$(shasum -a 256 "$L" | cut -d ' ' -f 1)"

# --- 4. No yes: nothing is removed. ---
python3 -I "$CLOSE" remove run_a --yes "0000000000000000000000000000000000000000000000000000000000000000" > "$TMP/r0.out" 2>&1; rc=$?
check "a wrong yes: exit 3" is "$rc" 3
check "a wrong yes: says nothing removed" has "$TMP/r0.out" "nothing removed"
python3 -I "$CLOSE" remove run_a --yes "" > /dev/null 2>&1; rc=$?
check "an empty yes: exit 3" is "$rc" 3
python3 -I "$CLOSE" remove run_b --yes "$DIGEST" > /dev/null 2>&1; rc=$?
check "a yes for a run with no list: exit 3" is "$rc" 3
for p in "$WA1" "$WA2" "$WA3" "$A" "$ZA/coordinator/run_a/reviews/pr-1-x/report.md" "$HOME/.claude/projects/$(enc "$A")/s.jsonl"; do
  check "no yes: still there ${p#$TMP/}" test -e "$p"
done
check "no yes: no report written" sh -c "! ls '$ZA/closeouts/' | grep -q report"

# --- 5. The yes, with one path changed after it: that one is skipped and reported. ---
printf '%s\n' 'written after the yes' >> "$ZA/coordinator/run_a/outbox/m.md"
python3 -I "$CLOSE" remove run_a --yes "$DIGEST" > "$TMP/r1.out" 2>&1; rc=$?
check "remove with skips: exit 1" is "$rc" 1
check "the changed path is skipped" grep -qE "^SKIPPED	$ZA/coordinator/run_a/outbox	changed since the yes" "$TMP/r1.out"
check "the changed path is still there" test -f "$ZA/coordinator/run_a/outbox/m.md"
check "clean worktree 1 removed" gone "$WA1"
check "clean worktree 2 removed" gone "$WA2"
check "git no longer lists the removed worktrees" sh -c "! git -C '$A' worktree list | grep -qE 'session-0(1|2)'"
check "their branches deleted with git branch -d" sh -c "! git -C '$A' branch --list session-01 session-02 | grep -q ."
check "a worktree with untracked work: git refuses, never forced" grep -qE "^SKIPPED	$WA3	git worktree remove refused" "$TMP/r1.out"
check "  and its files are still there" test -f "$WA3/untracked-notes.txt"
check "the transcripts are removed" sh -c "! ls '$HOME/.claude/projects' '$HOME/profiles/w/projects' | grep -qE '^$(enc "$A")(-docs)?$|^$(enc "$WA1")$'"
check "review folders removed" gone "$ZA/coordinator/run_a/reviews"
check "scratch folders removed" sh -c "[ ! -e '$ZA/coordinator/run_a/checks' ] && [ ! -e '$ZA/coordinator/run_a/trial' ]"
check "the link in the state folder is removed as a link" gone "$ZA/coordinator/run_a/linkout"
check "  and what it pointed to is untouched" is "$(tree_sum "$TMP/outside")" "$OUT_SUM"
check "the ledger reservations for the repo removed" gone "$ZA/ledger/standin-proj-a.json"
check "state.json kept while something was skipped" test -f "$ZA/coordinator/run_a/state.json"
check "the kept clone is untouched" test -f "$A/docs/prd.md"
check "the report records the kept clone" python3 -I -c 'import json,sys,glob; r=json.load(open(glob.glob(sys.argv[1])[0])); sys.exit(0 if [k for k in r["kept"] if k["path"]==sys.argv[2]] else 1)' "$ZA/closeouts/run_a-report-*.json" "$A"
python3 -I "$CLOSE" remove run_a --yes "$DIGEST" > "$TMP/r1b.out" 2>&1; rc=$?
check "a yes is used once: the same yes again is refused (exit 3)" is "$rc" 3

# --- 6. The owner clears the untracked work, a new list, a new yes: nothing of run A is left. ---
rm -f "$WA3/untracked-notes.txt"
python3 -I "$CLOSE" list run_a --no-retention-terms > "$TMP/l2.out" 2>&1; rc=$?
check "second list: exit 0" is "$rc" 0
check "second list: the clone is listed now" inlist "$A"
DIGEST2=$(sed -n 's/^Yes digest: //p' "$TMP/l2.out")
python3 -I "$CLOSE" remove run_a --yes "$DIGEST2" > "$TMP/r2.out" 2>&1; rc=$?
check "second remove: exit 0" is "$rc" 0
for p in "$A" "$WA1" "$WA2" "$WA3" "$ZA/coordinator/run_a" "$ZA/ledger/standin-proj-a.json" \
         "$HOME/.claude/projects/$(enc "$A")" "$HOME/profiles/w/projects/$(enc "$WA1")" "$HOME/profiles/w/projects/$(enc "$A")-docs"; do
  check "no copy left: ${p#$TMP/}" gone "$p"
done
check "no file of run A left under the workspaces" sh -c "! find '$HOME/orca/workspaces/proj-a' -type f | grep -q ."
check "no transcript of run A left" sh -c "! grep -rhoE '\"cwd\":\"[^\"]*\"' '$HOME/.claude/projects' '$HOME/profiles/w/projects' | grep -E '\"cwd\":\"($A|$HOME/orca/workspaces/proj-a)(/[^\"]*)?\"'"
check "  and the other run's transcripts are still found by the same search" sh -c "grep -rhoE '\"cwd\":\"[^\"]*\"' '$HOME/.claude/projects' | grep -qF '\"cwd\":\"$B\"'"
check "the other run's clone untouched" is "$(tree_sum "$B")" "$B_SUM"
check "the other run's worktree untouched" is "$(tree_sum "$WB1")" "$WB_SUM"
check "the other run's state folder untouched" is "$(tree_sum "$ZA/coordinator/run_b")" "$SB_SUM"
check "the other run's transcripts untouched" sh -c "[ -f '$HOME/.claude/projects/$(enc "$B")/s.jsonl' ] && [ -f '$HOME/profiles/w/projects/$(enc "$WB1")/s.jsonl' ]"
check "the other run's ledger reservations untouched" test -f "$ZA/ledger/standin-proj-a-two.json"
check "an unrelated transcript untouched" test -f "$HOME/.claude/projects/unrelated-project/s.jsonl"
check "everything outside the roots untouched" is "$(tree_sum "$TMP/outside")" "$OUT_SUM"
check "the link out of the transcripts folder untouched" test -L "$HOME/.claude/projects/$(enc "$A")-evil"
check "the recorded workspace link untouched" test -L "$WA4"

# --- 7. A clone or worktree that holds work found nowhere else is skipped and reported, and loses nothing. ---
files_sum() { (cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort | xargs cat | shasum | cut -d ' ' -f 1); }
unsafe() {  # unsafe <name> <setup function>: a clone with one worktree, set up by the function, then closed out
  local n=$1 setup=$2 c="$HOME/code/$1" w="$HOME/orca/workspaces/$1/session-01"
  git init -q -b main "$c"; printf '%s\n' '# Stand-in' > "$c/README.md"; printf '%s\n' 'Client: Stand-in Client Co' > "$c/CLAUDE.md"
  git -C "$c" add -A && git -C "$c" commit -q -m "Stand-in start"
  git -C "$c" remote add origin "https://github.com/standin/$n.git"
  [ -n "$NOPUSH" ] || mirror "$c" "$n"
  mkdir -p "$HOME/orca/workspaces/$n"; git -C "$c" worktree add -q -b session-01 "$w"
  state "run_$n" "standin/$n" "$c" "{\"d1\":{\"worktree\":\"$w\",\"branch\":\"session-01\"}}"
  $setup "$c" "$w"
  U_BEFORE=$(files_sum "$c")
  python3 -I "$CLOSE" list "run_$n" --contract "stand-in contract" > "$TMP/$n-l.out" 2>&1
  python3 -I "$CLOSE" remove "run_$n" --yes "$(sed -n 's/^Yes digest: //p' "$TMP/$n-l.out")" > "$TMP/$n-r.out" 2>&1; U_RC=$?
}
s_unmerged() { printf '%s\n' 'unmerged' > "$1/u.txt"; git -C "$1" checkout -q -b feature; git -C "$1" add u.txt; git -C "$1" commit -q -m "Unmerged"; git -C "$1" checkout -q main; }
s_dirty() { printf '%s\n' 'edit' >> "$1/README.md"; }
s_untracked() { printf '%s\n' 'new' > "$1/new.txt"; }
s_stash() { printf '%s\n' 'edit' >> "$1/README.md"; git -C "$1" stash push -q -m standin; }
s_detached() { printf '%s\n' 'x' > "$2/x.txt"; git -C "$2" add x.txt; git -C "$2" checkout -q --detach; git -C "$2" commit -q -m "Unreachable"; }
s_unpushed_main() { printf '%s\n' 'local only' > "$1/l.txt"; git -C "$1" add l.txt; git -C "$1" commit -q -m "Local only"; }
s_merged_unpushed() { s_unmerged "$1"; git -C "$1" merge -q --no-ff feature -m "Merge feature"; }
for v in unmerged dirty untracked stash unpushed_main merged_unpushed; do
  unsafe "case-$v" "s_$v"
  c="$HOME/code/case-$v"
  check "$v: exit 1" is "$U_RC" 1
  check "$v: the clone is skipped and the reason reported" grep -qE "^SKIPPED	$c	kept, it holds work" "$TMP/case-$v-r.out"
  check "$v: nothing in the clone is lost" is "$(files_sum "$c")" "$U_BEFORE"
done
check "unpushed main: the reason says not pushed" grep -qF "branch main has commits that are not pushed" "$TMP/case-unpushed_main-r.out"
check "a branch merged into an unpushed main is kept too" sh -c "git -C '$HOME/code/case-merged_unpushed' rev-parse -q --verify refs/heads/feature && [ -f '$HOME/code/case-merged_unpushed/u.txt' ]"
# No remote-tracking refs at all: nothing is pushed anywhere, so the clone is kept (and its worktree branch is not "pushed").
# With no worktree, the clone check itself reports "nothing pushed anywhere".
c0="$HOME/code/case-norefs-bare"; git init -q -b main "$c0"; printf '%s\n' x > "$c0/a"; git -C "$c0" add -A; git -C "$c0" commit -q -m x
check "a clone with no remote refs: reported as nothing pushed anywhere" python3 -I -c 'import importlib.util,sys; sp=importlib.util.spec_from_file_location("c",sys.argv[1]); m=importlib.util.module_from_spec(sp); sp.loader.exec_module(m); sys.exit(0 if "nothing pushed anywhere" in (m.clone_holds_work(sys.argv[2]) or "") else 1)' "$CLOSE" "$c0"
NOPUSH=1 unsafe "case-noremote" true
c="$HOME/code/case-noremote"
check "no remote refs: exit 1" is "$U_RC" 1
check "no remote refs: the worktree branch is skipped as not pushed" grep -qF "is not pushed" "$TMP/case-noremote-r.out"
check "no remote refs: the clone is kept and reported" grep -qE "^SKIPPED	$c	" "$TMP/case-noremote-r.out"
check "no remote refs: the clone is still there" test -f "$c/README.md"
check "no remote refs: the worktree is kept too" test -d "$HOME/orca/workspaces/case-noremote/session-01"
# Merged into the default branch, which is pushed: nothing is left only here, so the clone goes.
s_merged_pushed() { s_unmerged "$1"; git -C "$1" merge -q --no-ff feature -m "Merge feature"; git -C "$1" push -q mirror main; git -C "$1" fetch -q mirror; }
unsafe "case-mergedpushed" s_merged_pushed
check "merged and pushed: exit 0" is "$U_RC" 0
check "merged and pushed: the clone is removed" gone "$HOME/code/case-mergedpushed"
# Not merged, but pushed: the work exists on the remote, so by the rule (the tip is on a remote-tracking ref) the clone goes.
s_unmerged_pushed() { s_unmerged "$1"; git -C "$1" push -q mirror feature; git -C "$1" fetch -q mirror; }
unsafe "case-unmergedpushed" s_unmerged_pushed
check "not merged but pushed: exit 0" is "$U_RC" 0
check "not merged but pushed: the clone is removed (the work is on the remote)" gone "$HOME/code/case-unmergedpushed"
# A branch whose name starts with -: handled by --, never read as an option.
s_dash() { git -C "$1" update-ref refs/heads/-dash "$(git -C "$1" rev-parse main)"; }
unsafe "case-dash" s_dash
check "a branch named -dash: exit 0, no git error" is "$U_RC" 0
check "a branch named -dash: the clone is removed" gone "$HOME/code/case-dash"
# A worktree on main, master or prod is skipped, never removed.
c="$HOME/code/case-prot"; git init -q -b main "$c"; printf '%s\n' '# Stand-in' > "$c/README.md"; printf '%s\n' 'Client: Stand-in Client Co' > "$c/CLAUDE.md"
git -C "$c" add -A && git -C "$c" commit -q -m "Stand-in start"; git -C "$c" remote add origin "https://github.com/standin/case-prot.git"
mirror "$c" case-prot; git -C "$c" checkout -q -b dev; git -C "$c" branch master; git -C "$c" branch prod
mkdir -p "$HOME/orca/workspaces/case-prot"; wl=""
for b in main master prod; do git -C "$c" worktree add -q "$HOME/orca/workspaces/case-prot/$b" "$b"; wl="$wl,\"d$b\":{\"worktree\":\"$HOME/orca/workspaces/case-prot/$b\",\"branch\":\"$b\"}"; done
state run_case-prot standin/case-prot "$c" "{${wl#,}}"
python3 -I "$CLOSE" list run_case-prot --contract "stand-in contract" > "$TMP/prot-l.out" 2>&1
python3 -I "$CLOSE" remove run_case-prot --yes "$(sed -n 's/^Yes digest: //p' "$TMP/prot-l.out")" > "$TMP/prot-r.out" 2>&1; rc=$?
check "protected branches: exit 1" is "$rc" 1
for b in main master prod; do
  check "a worktree on $b is skipped" grep -qE "^SKIPPED	$HOME/orca/workspaces/case-prot/$b	branch $b is protected" "$TMP/prot-r.out"
  check "  and is still there" test -d "$HOME/orca/workspaces/case-prot/$b"
done
check "  and the clone is kept" test -d "$c/.git"
check "unmerged: the branch is still there" sh -c "git -C '$HOME/code/case-unmerged' rev-parse -q --verify refs/heads/feature"
check "dirty: the edit is still there" has "$HOME/code/case-dirty/README.md" "edit"
check "untracked: the file is still there" test -f "$HOME/code/case-untracked/new.txt"
check "stash: the stash is still there" sh -c "git -C '$HOME/code/case-stash' stash list | grep -q standin"
check "the clean worktrees of these runs were still removed" sh -c "[ ! -e '$HOME/orca/workspaces/case-unmerged/session-01' ] && [ ! -e '$HOME/orca/workspaces/case-stash/session-01' ]"
unsafe "case-detached" s_detached
c="$HOME/code/case-detached"; w="$HOME/orca/workspaces/case-detached/session-01"
check "detached worktree with an unreachable commit: skipped and reported" grep -qE "^SKIPPED	$w	detached HEAD holds a commit" "$TMP/case-detached-r.out"
check "  its commit and file are still there" sh -c "git -C '$w' log -1 --format=%s | grep -qx Unreachable && [ -f '$w/x.txt' ]"
check "  and the clone is kept with it" test -d "$c/.git"

echo
if [ "$fails" = 0 ]; then echo "All checks are right."; exit 0; fi
echo "$fails check(s) are wrong."
exit 1
