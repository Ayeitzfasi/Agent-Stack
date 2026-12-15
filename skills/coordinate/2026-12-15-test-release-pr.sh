#!/bin/bash
# No network. A fake gh permits only reads, one proposal POST and body-only PATCH.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export ZEROE_AGENTIC_DIR="$tmp/state" FIX="$tmp" PATH="$tmp:$PATH"
state() { python3 -IB "$here/2026-12-06-round-state.py" "$@"; }
printf '%s\n' '#!/bin/sh' 'exec python3 -I "$FIX/fake.py" "$@"' > "$tmp/gh"
chmod +x "$tmp/gh"
cat > "$tmp/fake.py" <<'PY'
import json, os, sys
from pathlib import Path

args = sys.argv[1:]
root = Path(os.environ["FIX"])
case = os.environ["SCENARIO"]
head, prod = "a"*40, "b"*40
repo = "example/app"
url = "https://github.com/" + repo
pr = dict(number=7, state="open", body="Owner notes", auto_merge=None,
          head=dict(ref="main", sha=head, repo=dict(full_name=repo)),
          base=dict(ref="prod", sha=prod, repo=dict(full_name=repo)))
def answer(data):
    print(json.dumps(data))
    sys.exit(0)

if args[:2] == ["run", "list"]:
    answer([dict(headSha=head, status="completed", conclusion="failure" if case == "red" else "success",
                 databaseId=12, workflowName="Checks", url=url+"/actions/runs/12")])
if args[:2] == ["pr", "view"]:
    answer(dict(number=7, url=url+"/pull/7", state="OPEN", baseRefName="prod",
                headRefName="main", headRefOid=head, changedFiles=1, isCrossRepository=False))
if args[:3] != ["api", "--hostname", "github.com"] or not args[3].startswith("repos/example/app/"):
    (root/"unexpected").write_text(str(args))
    sys.exit(1)
path = args[3][len("repos/example/app/"):]
if "-X" in args or len(args)>4 and args[4:] != ["--paginate","--slurp"]:
    method = args[5]
    fields = dict(x.split("=",1) for x in args[7::2])
    if not (args[4]=="-X" and args[6::2]==["-f"]*len(fields) and (
            (path=="pulls" and method=="POST" and set(fields)=={"base","head","title","body"}
             and fields["head"]=="main" and fields["base"]=="prod")
            or (path=="pulls/7" and method=="PATCH" and set(fields)=={"body"}))):
        (root/"unexpected").write_text(str(args))
        sys.exit(1)
    with (root/"writes").open("a") as out:
        print(method, file=out)
    if case=="race" and method=="POST":
        sys.exit(1)
    pr["body"]=fields["body"]
    (root/"body").write_text(pr["body"])
    answer(pr)
if path=="git/ref/heads/main":
    answer(dict(object=dict(sha="f"*40 if case=="moved" else head)))
if path=="git/matching-refs/heads/prod":
    answer([dict(ref="refs/heads/prod-old" if case=="absent" else "refs/heads/prod", object=dict(sha=prod))])
if path=="compare/"+prod+"..."+head+"?per_page=100":
    def commit(sha,parent,title):
        return dict(sha=sha,parents=[dict(sha=parent)],commit=dict(message=title))
    answer([dict(ahead_by=0 if case=="empty" else 2,files=[] if case=="nodiff" else [{}],
                 commits=[commit("c"*40,prod,"Make exports searchable")]),
            dict(commits=[commit(head,"c"*40,"Merge session 17: APP-7, Show overdue invoices")])])
if path=="pulls?state=open&base=prod&head=example:main":
    if case=="duplicate": answer([pr,pr])
    if case=="auto": pr["auto_merge"]={"enabled":True}
    if case=="fork": pr["head"]["repo"]["full_name"]="other/app"
    if case=="repeat": pr["body"]=(root/"body").read_text()
    answer([] if case=="create" or (case=="race" and not (root/"writes").exists()) else [pr])
(root/"unexpected").write_text(str(args))
sys.exit(1)
PY
export SCENARIO=create
git -C "$tmp" init -q
state init run_release --repo example/app --repo-path "$tmp" >/dev/null
url=https://github.com/example/app/pull/7
count=0
pass() { count=$((count+1)); echo "OK $1"; }
proposal() { state release-pr run_release; }
for SCENARIO in absent empty nodiff moved red; do
    state set-pr run_release "https://github.com/example/app/pull/$count" status=merged >/dev/null
    proposal > "$tmp/out"
    test ! -s "$tmp/out" && test ! -e "$tmp/writes" || exit 1
    case "$SCENARIO" in
        red|moved) grep -q release_pending "$tmp/state/coordinator/run_release/state.json" ;;
        *) if grep -q release_pending "$tmp/state/coordinator/run_release/state.json"; then exit 1; fi ;;
    esac
    pass "quiet on $SCENARIO"
done
SCENARIO=create
test "$(proposal)" = "$url"
test "$(cat "$tmp/writes")" = POST
for part in "What goes live" "Make exports searchable" "Show overdue invoices" "How it was tested" "actions/runs/12" "How to undo it"; do grep -Fq "$part" "$tmp/body"; done
pass "one new proposal with both pages, checks and rollback"
SCENARIO=existing
test "$(proposal)" = "$url"
grep -q "Owner notes" "$tmp/body"
test "$(tail -1 "$tmp/writes")" = PATCH
pass "existing proposal keeps hand-written notes"
SCENARIO=repeat
test "$(proposal)" = "$url"
test "$(wc -l < "$tmp/writes" | tr -d ' ')" = 2
test "$(grep -cF "$url" "$tmp/state/needs-you.jsonl")" = 1
pass "same text needs no edit or second notice"
rm "$tmp/writes"
SCENARIO=race
test "$(proposal)" = "$url"
test "$(cat "$tmp/writes")" = "$(printf 'POST\nPATCH')"
pass "a competing creator wins, then only its body changes"
rm "$tmp/writes"
for SCENARIO in duplicate fork auto; do
    if proposal 2>"$tmp/err"; then exit 1; fi
    test ! -e "$tmp/writes"
    pass "refuse $SCENARIO"
done
"$here/2026-12-06-merge-check.sh" "$url" | grep -q '^owner: it targets prod'
test ! -e "$tmp/unexpected"
pass "merge-check routes to owner and no command merged, enabled auto-merge, pushed or deployed"
echo "$count passed, 0 wrong"
