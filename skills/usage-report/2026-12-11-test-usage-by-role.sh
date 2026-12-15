#!/bin/bash
# Test for the usage-by-role script. Prints one line per check:  OK|WRONG | check
# Exits 1 if any check is wrong. Run it from anywhere:
#   skills/usage-report/2026-12-11-test-usage-by-role.sh
#
# Everything is made up, in one mktemp folder deleted at the end: a projects folder of session
# logs, and a run folder with state.json and reviews/. The working folders named in the logs are
# plain strings (/Users/example/...): nothing reads them. It never reads ~/.claude.

HERE=$(cd "$(dirname "$0")" && pwd -P)
UBR="$HERE/2026-12-11-usage-by-role.py"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-usage-by-role-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
has() { grep -qF -- "$2" "$1"; }          # has <file> <text>
hasnt() { ! grep -qiF -- "$2" "$1"; }     # hasnt <file> <text>, any case
ubr() { python3 -I -B "$UBR" --projects "$TMP/projects" --run-dir "$TMP/run" "$@"; }
jq_() {  # jq_ <file> <python expression on d>: passes when the expression is true
  python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if eval(sys.argv[2]) else 1)' "$1" "$2"
}

# ---------- the made-up data
python3 -I - "$TMP" <<'PY'
import json, os, sys
tmp = sys.argv[1]
P = os.path.join(tmp, "projects")
RUN = os.path.join(tmp, "run")
MAIN = "/Users/example/work/example-kit"
WS = "/Users/example/work/ws"
WT = WS + "/example-kit"
SECRET = "SECRET-zz-9137-do-not-print"
n = [0]

def call(t, inp=0, out=0, cr=0, cw=0, req=None, cwd=None, ep="cli", branch="", model="claude-opus-5-5",
         effort="medium", side=False):
    n[0] += 1
    e = {"type": "assistant", "timestamp": t, "requestId": req or "req_%d" % n[0], "uuid": "u%d" % n[0],
         "entrypoint": ep, "gitBranch": branch, "effort": effort, "isSidechain": side,
         "message": {"model": model, "content": [{"type": "text", "text": SECRET}],
                     "usage": {"input_tokens": inp, "output_tokens": out, "cache_read_input_tokens": cr,
                               "cache_creation_input_tokens": cw}}}
    if cwd:
        e["cwd"] = cwd
    return e

def person(t, cwd, text=SECRET):
    return {"type": "user", "timestamp": t, "uuid": "p%d" % t.__hash__(), "cwd": cwd,
            "message": {"role": "user", "content": text}}

def write(folder, sid, lines, sub=None):
    d = os.path.join(P, folder, sid, "subagents") if sub else os.path.join(P, folder)
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, (sub or sid) + ".jsonl"), "w") as f:
        for e in lines:
            f.write((e if isinstance(e, str) else json.dumps(e)) + "\n")

def folder(cwd):
    return cwd.replace("/", "-")

# This week (to the end of 10 Dec 2026).
# Coordinator: one call sent twice under one requestId (counted once), and a subagent.
c = MAIN
write(folder(c), "aaaa0001-coord", [
    person("2026-12-08T09:00:00Z", c),
    call("2026-12-08T09:00:10Z", inp=100, out=10, cr=1000, req="req_coord", cwd=c, branch="main"),
    call("2026-12-08T09:00:11Z", inp=100, out=10, cr=1000, req="req_coord", cwd=c, branch="main"),
    "this line is not JSON " + "SECRET-zz-9137-do-not-print",
])
write(folder(c), "aaaa0001-coord", [call("2026-12-08T09:01:00Z", inp=200, cwd=c, side=True)], sub="agent-x1")
# Helper: claude -p in the main checkout.
write(folder(c), "aaaa0002-helper", [call("2026-12-08T10:00:00Z", inp=40, cwd=c, ep="sdk-cli")])
# Worker build for PR 41, and its fix-round worker (it has a parent).
write(folder(WT + "/feat-a"), "aaaa0003-build", [
    call("2026-12-05T10:01:00Z", inp=1000, cwd=WT + "/feat-a", branch="feat-a")])
write(folder(WT + "/feat-a-fix1"), "aaaa0004-fix", [
    call("2026-12-06T09:01:00Z", inp=500, cwd=WT + "/feat-a-fix1", branch="feat-a", effort="high")])
# Worker for PR 42 (fix_rounds 1, no parent): its first session builds, its second is a fix round.
write(folder(WT + "/feat-b"), "aaaa0005-b1", [call("2026-12-07T08:01:00Z", inp=10, cwd=WT + "/feat-b", branch="feat-b")])
write(folder(WT + "/feat-b"), "aaaa0006-b2", [call("2026-12-07T12:00:00Z", inp=20, cwd=WT + "/feat-b", branch="feat-b")])
# A temp folder.
write(folder("/private/tmp/zz-scratch"), "aaaa0007-temp", [call("2026-12-09T08:00:00Z", inp=30, cwd="/private/tmp/zz-scratch")])
# Hands-on: a made-up client folder, with a subagent.
hc = "/Users/example/clients/Acmeclientzz/app"
write(folder(hc), "aaaa0008-hands", [person("2026-12-09T09:00:00Z", hc),
                                     call("2026-12-09T09:00:05Z", inp=70, cwd=hc, branch="acmeclientzz-branch")])
write(folder(hc), "aaaa0008-hands", [call("2026-12-09T09:01:00Z", inp=10, cwd=hc)], sub="agent-h1")
# Unclassified: a workspace of the run that state.json does not name, and a log with no folder.
write(folder(WT + "/stray-ws"), "aaaa0009-stray", [call("2026-12-09T10:00:00Z", inp=5, cwd=WT + "/stray-ws")])
write("-nowhere", "aaaa0010-nocwd", [call("2026-12-09T11:00:00Z", inp=3)])
# The week before: the coordinator, and PR 40's build.
write(folder(c), "aaaa0011-coord-old", [call("2026-11-30T09:00:00Z", inp=500, cwd=c)])
write(folder(WT + "/feat-0"), "aaaa0012-build-old", [call("2026-11-29T10:01:00Z", inp=2000, cwd=WT + "/feat-0", branch="feat-0")])

# A log that is a link to a file outside the projects folder: never read.
with open(os.path.join(tmp, "outside.jsonl"), "w") as f:
    f.write(json.dumps(call("2026-12-09T12:00:00Z", inp=999999, cwd=c)) + "\n")
os.makedirs(os.path.join(P, "-linked"), exist_ok=True)
os.symlink(os.path.join(tmp, "outside.jsonl"), os.path.join(P, "-linked", "aaaa0099-link.jsonl"))

# The run folder.
U = "https://github.com/example-org/example-kit/pull/"
state = {
    "run_id": "run_test1", "repo": "example-org/example-kit", "repo_path": MAIN,
    "settings": {"workspaces_root": WS},
    "workers": {
        "ctx_0": {"task_id": "task_0", "branch": "feat-0", "worktree": WT + "/feat-0", "pr": U + "40",
                  "parent": None, "started_at": "2026-11-29T10:00:00Z", "status": "merged"},
        "ctx_a": {"task_id": "task_a", "branch": "feat-a", "worktree": WT + "/feat-a", "pr": U + "41",
                  "parent": None, "started_at": "2026-12-05T10:00:00Z", "status": "done"},
        "ctx_afix": {"task_id": "task_a", "branch": "feat-a", "worktree": WT + "/feat-a-fix1", "pr": U + "41",
                     "parent": "ctx_a", "started_at": "2026-12-06T09:00:00Z", "status": "done"},
        "ctx_b": {"task_id": "task_b", "branch": "feat-b", "worktree": WT + "/feat-b", "pr": U + "42",
                  "parent": None, "started_at": "2026-12-07T08:00:00Z", "status": "running"},
    },
    "prs": {
        U + "40": {"branch": "feat-0", "dispatches": ["ctx_0"], "fix_rounds": 0, "status": "merged"},
        U + "41": {"branch": "feat-a", "dispatches": ["ctx_a", "ctx_afix"], "fix_rounds": 1, "status": "merged"},
        U + "42": {"branch": "feat-b", "dispatches": ["ctx_b"], "fix_rounds": 1, "status": "open"},
    },
}
os.makedirs(RUN)
with open(os.path.join(RUN, "state.json"), "w") as f:
    json.dump(state, f)

def review(root, name, reviewers, model="claude-opus-5-5"):
    """A review folder as the kit's review runner leaves it: one claude-<reviewer>.json per
    reviewer, each with its .err file, and a prompt file that is not read."""
    d = os.path.join(root, name)
    os.makedirs(d)
    for who, inp in reviewers.items():
        with open(os.path.join(d, "claude-%s.json" % who), "w") as f:
            json.dump({"type": "result", "result": SECRET, "session_id": "rev-%s-%s" % (name, who),
                       "num_turns": 4, "duration_ms": 1000, "total_cost_usd": 1.5,
                       "usage": {"input_tokens": inp, "output_tokens": 0, "cache_read_input_tokens": 0,
                                 "cache_creation_input_tokens": 0},
                       "modelUsage": {model: {"inputTokens": inp}}}, f)
        with open(os.path.join(d, "claude-%s.err" % who), "w") as f:
            f.write(json.dumps({"usage": {"input_tokens": 777777}}) + "\n")   # never read
    with open(os.path.join(d, "prompt.json"), "w") as f:
        json.dump({"usage": {"input_tokens": 888888}}, f)                     # never read

R = os.path.join(RUN, "reviews")
review(R, "pr-41-20261206T100000Z.abc123", {"security": 100, "qa": 100, "reuse": 100})
review(R, "pr-41-20261207T100000Z.def456", {"security": 50, "qa": 50})          # ran again
review(R, "pr-40-20261130T100000Z.old001", {"security": 400, "qa": 300, "reuse": 300})
review(R, "not-a-review-folder", {"qa": 50})                                    # skipped: not named pr-N-time
review(R, "pr-41-20261399T000000Z.bad999", {"qa": 50})                           # skipped: month 13 is not a date
review(R, "pr-41-20261208T100000Z.noout1", {})                                  # no claude-*.json: listed as skipped
with open(os.path.join(R, "pr-41-20261208T100000Z.noout1", "claude-security.err"), "w") as f:
    f.write("the reviewer failed\n")
review(R, "pr-41-20261208T110000Z.broke1", {})                                  # its one claude-*.json is not JSON: skipped
with open(os.path.join(R, "pr-41-20261208T110000Z.broke1", "claude-qa.json"), "w") as f:
    f.write("not json\n")

# A second run: a build worker and its fix worker on the same worktree (the real fix-round
# layout: the fix worker has --parent), a worker's subagent, and a stand-in run's reviews.
P2 = os.path.join(tmp, "projects2")
RUN2 = os.path.join(tmp, "run2")
WC = WS + "/example-kit/feat-c"
P = P2
write(folder(WC), "cccc0001-build", [call("2026-12-08T08:01:00Z", inp=60, cwd=WC, branch="feat-c")])
write(folder(WC), "cccc0001-build", [call("2026-12-08T08:05:00Z", inp=6, cwd=WC, side=True)], sub="agent-c1")
write(folder(WC), "cccc0002-fix", [call("2026-12-08T14:01:00Z", inp=30, cwd=WC, branch="feat-c")])
state2 = {
    "run_id": "run_test2", "repo": "example-org/example-kit", "repo_path": MAIN,
    "settings": {"workspaces_root": WS},
    "workers": {
        "ctx_c": {"task_id": "task_c", "branch": "feat-c", "worktree": WC, "pr": U + "43",
                  "parent": None, "started_at": "2026-12-08T08:00:00Z", "status": "done"},
        "ctx_cfix": {"task_id": "task_c", "branch": "feat-c", "worktree": WC, "pr": U + "43",
                     "parent": "ctx_c", "started_at": "2026-12-08T14:00:00Z", "status": "done"},
    },
    "prs": {U + "43": {"branch": "feat-c", "dispatches": ["ctx_c", "ctx_cfix"], "fix_rounds": 1,
                       "status": "merged"}},
}
os.makedirs(RUN2)
with open(os.path.join(RUN2, "state.json"), "w") as f:
    json.dump(state2, f)
review(os.path.join(RUN2, "reviews"), "pr-43-20261208T120000Z.r1", {"security": 10, "qa": 10})
review(os.path.join(tmp, "standin", "reviews"), "pr-43-20261208T160000Z.s1",
       {"security": 20, "qa": 20, "reuse": 20})
PY

UNTIL=(--since 2026-12-04 --until 2026-12-10)
ubr "${UNTIL[@]}" --format json > "$TMP/out.json" 2> "$TMP/err.json"; rc=$?
ubr "${UNTIL[@]}" > "$TMP/out.md" 2> "$TMP/err.md"; rc2=$?
ubr --until 2026-12-10 --weekly-line > "$TMP/out.weekly" 2> "$TMP/err.weekly"; rc3=$?
check "json, md and the weekly line run cleanly, with no error output" bash -c "[ $rc = 0 ] && [ $rc2 = 0 ] && [ $rc3 = 0 ] && [ ! -s '$TMP/err.json' ] && [ ! -s '$TMP/err.md' ] && [ ! -s '$TMP/err.weekly' ]"
[ "$rc" = 0 ] || cat "$TMP/err.json"

role() { echo "{r['role']: r for r in d['by_role']}"; }
# ---------- roles
check "coordinator: a cli session in the main checkout" jq_ "$TMP/out.json" "$(role)['coordinator']['weighted'] == 250"
check "helper: a claude -p session in the main checkout, and the coordinator's own subagents" \
  jq_ "$TMP/out.json" "$(role)['helper']['weighted'] == 240"
check "the coordinator's subagents are not a 'coordinator > subagents' row" jq_ "$TMP/out.json" \
  "'coordinator > subagents' not in $(role)"
check "worker build: matched through worktree and branch" jq_ "$TMP/out.json" "$(role)['worker build']['weighted'] == 1010"
check "worker fix round: a worker with a parent, or a later session of a pull request with fix rounds" \
  jq_ "$TMP/out.json" "$(role)['worker fix round']['weighted'] == 520 and $(role)['worker fix round']['sessions'] == 2"
check "review run: counted from every claude-<reviewer>.json in its folder" jq_ "$TMP/out.json" \
  "$(role)['review run']['weighted'] == 400 and d['total']['review_runs'] == 2 and d['total']['reviewer_runs'] == 5"
check "review run: one call row per reviewer turn" jq_ "$TMP/out.json" "$(role)['review run']['calls'] == 20"
check "review run: .err and other files in a review folder are not read" jq_ "$TMP/out.json" "d['total']['input'] < 777777"
check "a review folder with no readable claude-<reviewer>.json is listed as skipped, with a count" jq_ "$TMP/out.json" \
  "d['review_folders_skipped'] == {'count': 2, 'folders': ['pr-41-20261208T100000Z.noout1', 'pr-41-20261208T110000Z.broke1']}"
check "md lists the skipped review folders" has "$TMP/out.md" "## Review folders skipped (2)"
check "md names the skipped review folder" has "$TMP/out.md" "pr-41-20261208T100000Z.noout1"
check "temp folder" jq_ "$TMP/out.json" "$(role)['temp folder']['weighted'] == 30"
check "hands-on: one line, its subagent folded in" jq_ "$TMP/out.json" \
  "$(role)['other projects (hands-on)']['weighted'] == 80 and not any('hands-on) >' in r for r in $(role))"
check "unclassified sessions are listed, with why" jq_ "$TMP/out.json" \
  "len(d['unclassified']) == 2 and {u['weighted'] for u in d['unclassified']} == {5, 3} and all(u['why'] for u in d['unclassified'])"
check "unclassified shows in md" has "$TMP/out.md" "## Unclassified (2)"
check "md names why a session is unclassified" has "$TMP/out.md" "a session in a workspace of the run that state.json does not name"
# ---------- counting
check "a repeated requestId counts once" jq_ "$TMP/out.json" "$(role)['coordinator']['calls'] == 1"
check "weights: input 1, cache read 0.1, output 5" jq_ "$TMP/out.json" "d['weights'] == {'input': 1.0, 'cacheCreation': 1.25, 'cacheRead': 0.1, 'output': 5.0}"
check "the total adds every role" jq_ "$TMP/out.json" "d['total']['weighted'] == 2538 and abs(sum(r['weighted'] for r in d['by_role']) - 2538) < 0.01"
check "the week before is not in this window" jq_ "$TMP/out.json" "d['total']['input'] < 3000"
check "a log that is a link out of the projects folder is not read" jq_ "$TMP/out.json" "d['total']['input'] < 999999 and d['skipped'] >= 1"
check "a review folder with another name, or a time that is not a date, is skipped" jq_ "$TMP/out.json" "$(role)['review run']['sessions'] == 2"
check "the note says a relative measure, not the plan's limit" has "$TMP/out.md" "relative measure"
check "md says it is not the plan's limit" has "$TMP/out.md" "not the plan's limit"
# ---------- breakdowns
check "by account: unknown, said plainly" jq_ "$TMP/out.json" "d['by_account'][0]['account'] == 'unknown' and 'Account: unknown' in d['account_note']"
check "md shows account: unknown" has "$TMP/out.md" "Account: unknown."
check "by model and effort" jq_ "$TMP/out.json" \
  "any(m['model'] == 'claude-opus-5-5' and m['effort'] == 'high' and m['weighted'] == 500 for m in d['by_model'])"
check "by this repo's task" jq_ "$TMP/out.json" \
  "{t['task']: t['total'] for t in d['by_task']}['feat-a'] == 1900"
check "md heads the task table 'By this repo's task' (KIT-28)" has "$TMP/out.md" "## By this repo's task"
check "md never hardcodes the fixture or product name" bash -c "! grep -qE '(example-kit|Agent-Stack) task' '$TMP/out.md'"
check "per merged PR adds build, fix rounds and reviews" jq_ "$TMP/out.json" \
  "d['merged_prs'] == [{'pr': '#41', 'task': 'feat-a', 'build': 1000.0, 'fix_rounds': 500.0, 'reviews': 400.0, 'review_runs': 2, 'reviewer_runs': 5, 'reviews_again': 1, 'total': 1900.0}]"
check "an open PR is not a merged one" jq_ "$TMP/out.json" "not any(m['pr'] == '#42' for m in d['merged_prs'])"
check "share spent on fix rounds" jq_ "$TMP/out.json" "abs(d['shares']['fix_rounds'] - 520 / 2538) < 0.0001"
check "share spent on reviews that ran again" jq_ "$TMP/out.json" \
  "abs(d['shares']['reviews_ran_again'] - 100 / 2538) < 0.0001 and d['shares']['reviews_ran_again_runs'] == 1"
check "share of input that was a cache read" jq_ "$TMP/out.json" "abs(d['shares']['cache_read_of_input'] - 1000 / 3388) < 0.0001"
check "each session's largest and average context" jq_ "$TMP/out.json" \
  "any(s['role'] == 'coordinator' and s['largest_context'] == 1100 and s['average_context'] == 1100 for s in d['sessions'])"
check "hands-on is one line in context per session" jq_ "$TMP/out.json" \
  "[s['session'] for s in d['sessions'] if s['role'] == 'other projects (hands-on)'] == ['(sessions: 1)']"
# ---------- what never shows
for f in out.json out.md out.weekly; do
  check "no made-up client folder name in $f" hasnt "$TMP/$f" "acmeclientzz"
  check "no made-up secret from message text in $f" hasnt "$TMP/$f" "SECRET-zz"
  check "no folder path in $f" hasnt "$TMP/$f" "/Users/example"
done
check "no session log was written to" bash -c "[ -z \"\$(find '$TMP/projects' -newer '$TMP/run/state.json' -type f)\" ]"
# ---------- the weekly line
check "the weekly line is one line" bash -c "[ \$(wc -l < '$TMP/out.weekly') = 1 ]"
check "weekly: total with the change on the week before" has "$TMP/out.weekly" "7 days to 10 Dec 2026 (UTC): 2.5k weighted (-27% on the week before)"
check "weekly: the top three roles" has "$TMP/out.weekly" "top roles: worker build 40%, worker fix round 20%, review run 16%"
check "weekly: per merged PR, against the week before" has "$TMP/out.weekly" "per merged pull request 1.9k weighted over 1 (-37% on the week before"
ubr --until 2026-11-20 --weekly-line > "$TMP/out.weekly2"
check "weekly: a quiet fortnight says so" has "$TMP/out.weekly2" "no merged pull request this week"
# ---------- the second run: build and fix worker on one worktree, a worker's subagent, --reviews
ubr2() { python3 -I -B "$UBR" --projects "$TMP/projects2" --run-dir "$TMP/run2" --since 2026-12-08 --until 2026-12-08 --format json "$@"; }
ubr2 > "$TMP/out2.json" 2> "$TMP/err2"; r1=$?
ubr2 --reviews "$TMP/standin/reviews" --reviews "$TMP/run2/reviews" --reviews "$TMP/standin/reviews" \
  > "$TMP/out3.json" 2> "$TMP/err3"; r2=$?
check "the second run runs cleanly, with and without --reviews" bash -c "[ $r1 = 0 ] && [ $r2 = 0 ] && [ ! -s '$TMP/err2' ] && [ ! -s '$TMP/err3' ]"
check "same worktree: the build worker's session is the build" jq_ "$TMP/out2.json" "$(role)['worker build']['weighted'] == 60"
check "same worktree: the fix worker's session (it has a parent) is the fix round" jq_ "$TMP/out2.json" \
  "$(role)['worker fix round']['weighted'] == 30 and $(role)['worker fix round']['sessions'] == 1"
check "a worker's subagents stay under its role, not helper" jq_ "$TMP/out2.json" \
  "$(role)['worker build > subagents']['weighted'] == 6 and 'helper' not in $(role)"
check "without --reviews: only the run's own review folder" jq_ "$TMP/out2.json" \
  "$(role)['review run']['weighted'] == 20 and d['total']['review_runs'] == 1 and d['total']['reviewer_runs'] == 2"
check "--reviews adds the stand-in run's review folders" jq_ "$TMP/out3.json" "$(role)['review run']['weighted'] == 80"
check "--reviews: a folder reached twice, or the run's own reviews/ again, counts once" jq_ "$TMP/out3.json" \
  "d['total']['review_runs'] == 2 and d['total']['reviewer_runs'] == 5"
check "--reviews: the merged pull request adds build, fix round and both reviews" jq_ "$TMP/out3.json" \
  "d['merged_prs'] == [{'pr': '#43', 'task': 'feat-c', 'build': 66.0, 'fix_rounds': 30.0, 'reviews': 80.0, 'review_runs': 2, 'reviewer_runs': 5, 'reviews_again': 1, 'total': 176.0}]"
check "--reviews that is not a folder is refused" bash -c "! python3 -I -B '$UBR' --projects '$TMP/projects2' --run-dir '$TMP/run2' --reviews '$TMP/nope' 2>/dev/null"

# ---------- arguments
check "--help runs" python3 -I "$UBR" --help
check "--projects is required: no default folder" bash -c "! python3 -I -B '$UBR' --run-dir '$TMP/run' 2>/dev/null"
check "--run-dir is required" bash -c "! python3 -I -B '$UBR' --projects '$TMP/projects' 2>/dev/null"
check "a run folder with no state.json is refused" bash -c "! python3 -I -B '$UBR' --projects '$TMP/projects' --run-dir '$TMP/projects' 2>/dev/null"
check "a bad date is refused" bash -c "! python3 -I -B '$UBR' --projects '$TMP/projects' --run-dir '$TMP/run' --since nope 2>/dev/null"

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$fails check(s) wrong."; exit 1
