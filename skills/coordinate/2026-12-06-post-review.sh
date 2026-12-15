#!/bin/bash
# Legacy helper for an explicitly authorised coordinator comment. Rounds do not post.
#
#   skills/coordinate/2026-12-06-post-review.sh <run id> <pull request URL>
#
# It takes nothing else, so nothing but review-pr can choose the comment's text. It:
#   1. checks the URL is https://github.com/<the run's repo>/pull/<n> (the state helper's check-url);
#   2. takes the newest review folder for that pull request in the state folder's reviews/: the
#      newest pr-<n>-<time>.<random> that review-pr made, by the time in its name, then by when it
#      last changed;
#   3. checks that the folder, head.txt and comment.md are real files, not links, owned by this
#      user and private to it, as review-pr leaves them, and that the folder is not under outbox/
#      or rounds/, the only places a round may write;
#   4. checks that head.txt is the pull request's current full head sha (gh pr view), and that
#      comment.md's first line is "Coordinator review: PASS at <that sha>" or "... BLOCKED at <that sha>";
#   5. asks the plugin's guard hook whether this session may post it. The guard reads only the
#      command Claude Code is about to run, so it never sees the gh call inside this script. The
#      script hands the guard that call, "gh pr comment <url> --body-file <comment.md>", as Claude
#      Code would, and does what it says. Which sessions may post is the guard's rule
#      (rule_comments and refuse_unless_coordinator in hooks/2026-12-06-guard-hard-rules.sh), not this script's;
#   6. posts comment.md with gh pr comment --body-file;
#   7. on a PASS only, posts one evidence comment beside it (KIT-223, plan task "A full evidence
#      trail on every merge"), so "who approved this, and on what evidence" is answered on GitHub,
#      not only on this Mac. Its body (evidence.md in the review folder) holds the reviewed head
#      commit, each reviewer's verdict and full report, the checks and their results, and the run
#      whose coordinator merges it ("merged by the coordinator of run <run id>": the GitHub
#      account on the merge is the owner's until separate identities come, wave 5). Its first line
#      is the marker <!-- zeroe-evidence head=<sha> run=<run id> -->, never "Coordinator review:",
#      so the guard's newest-review rule never reads it. The release-notes helper lists these.
#      - One comment per head: a comment of this account with the same head's marker is edited in
#        place (gh api PATCH), never a second one posted.
#      - GitHub takes at most 65,536 characters: past EVIDENCE_FOLD_AT the reports fold into
#        <details> blocks; past EVIDENCE_LIMIT each report keeps its head and a line saying where
#        the full one lives (the review folder, on the coordinator's Mac).
#      - Nothing secret leaves: every line is redacted with the share scan's secret shapes
#        (2026-12-12-share-scan.py, the kit's one list) and a home folder's name is
#        replaced with the placeholder "someone". A body that still matches a shape after that is not posted. When the
#        share scan cannot be loaded, nothing is posted.
#      - Reports go in fenced blocks, so nothing in them renders as HTML or mentions a person.
#      This step runs only after the guard let this session post step 6's comment, so it asks the
#      guard nothing new. It does not change the exit code: the PASS comment is the merge gate, and
#      a missing evidence comment is said on stderr, in a line starting "post-review: evidence:".
#
# Exit 0: posted. 4: head.txt is not the pull request's current head (the worker pushed after the
# review): check and review the new head. 5: the guard refuses this session; it prints the guard's
# reason. Leave the comment and the merge to the coordinator's own session. 1: it could not post
# (no review folder, a file review-pr did not leave as it should, gh failed, the guard could not
# be asked); it says why on stderr. 2: wrong arguments.

HERE=$(cd "$(dirname "$0")" && pwd -P)
STATE_PY="$HERE/2026-12-06-round-state.py"
GUARD=$(cd "$HERE/../.." 2>/dev/null && pwd -P)/hooks/2026-12-06-guard-hard-rules.sh
JQ=$(command -v jq || echo /usr/bin/jq)

run=${1-}; url=${2-}
if [ -z "$run" ] || [ -z "$url" ] || [ $# -ne 2 ]; then
  echo "usage: $0 <run id> <pull request URL>" >&2
  exit 2
fi
fail() { echo "post-review: $*" >&2; exit 1; }
case "$run" in *[!A-Za-z0-9_.-]*) fail "not a run id: $run" ;; esac

BASE=${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}
SDIR="$BASE/coordinator/$run"
[ -f "$SDIR/state.json" ] || fail "no coordinator state for $run at $SDIR"
python3 -I "$STATE_PY" check-url "$url" --run "$run" >/dev/null 2>&1 \
  || fail "not a pull request URL of this run's repo: $url"
number=${url##*/pull/}

# Steps 2 and 3: the newest review folder, and only one review-pr left as it leaves them.
folder=$(python3 -I - "$SDIR" "$number" <<'__PY__'
import os, re, stat, sys
sdir, number = sys.argv[1], sys.argv[2]
reviews = os.path.join(sdir, "reviews")
def die(msg):
    print(msg, file=sys.stderr)
    sys.exit(1)
if os.path.islink(reviews) or not os.path.isdir(reviews):
    die("no review folder for pull request %s: %s is not there" % (number, reviews))
real = os.path.realpath(reviews)
if {"outbox", "rounds"} & set(real.split(os.sep)):
    die("the reviews folder %s is under outbox/ or rounds/, where a round may write" % real)
name_re = re.compile(r"^pr-%s-(\d{8}T\d{6}Z)\.[A-Za-z0-9]{6}$" % re.escape(number))
found = []
for name in os.listdir(reviews):
    m = name_re.match(name)
    path = os.path.join(reviews, name)
    if m and not os.path.islink(path) and os.path.isdir(path):
        found.append((m.group(1), os.lstat(path).st_mtime_ns, path))
if not found:
    die("no review folder for pull request %s in %s; run review-pr first" % (number, reviews))
path = max(found)[2]
uid = os.getuid()
for p in (path, os.path.join(path, "head.txt"), os.path.join(path, "comment.md")):
    try:
        st = os.lstat(p)
    except OSError:
        die("the newest review folder %s has no %s" % (path, os.path.basename(p)))
    kind_ok = stat.S_ISDIR(st.st_mode) if p == path else stat.S_ISREG(st.st_mode)
    if not kind_ok:
        die("%s is not a plain %s (a link?)" % (p, "folder" if p == path else "file"))
    if st.st_uid != uid or st.st_mode & 0o077:
        die("%s is not private to this user, so review-pr did not leave it so" % p)
print(path)
__PY__
) || exit 1

reviewed=$(head -n 1 "$folder/head.txt")
printf '%s' "$reviewed" | LC_ALL=C grep -Eqx '[0-9a-f]{40}' || fail "$folder/head.txt is not a full 40-character sha"
first=$(head -n 1 "$folder/comment.md")
case "$first" in
  "Coordinator review: PASS at $reviewed"|"Coordinator review: BLOCKED at $reviewed") ;;
  *) fail "the first line of $folder/comment.md is not 'Coordinator review: PASS|BLOCKED at <head.txt>'" ;;
esac

# Step 4: the review must be of the commit the pull request has now.
now=$(gh pr view "$url" --json headRefOid -q .headRefOid 2>/dev/null) || fail "gh could not read the head of $url"
now=$(printf '%s' "$now" | tr '[:upper:]' '[:lower:]')
if [ "$now" != "$reviewed" ]; then
  echo "post-review: the review in $folder is of $reviewed, but the pull request's head is now ${now:-unknown}; check and review the new head" >&2
  exit 4
fi

# Step 5: ask the guard, with the exact command this script would run.
[ -f "$GUARD" ] || fail "cannot find the guard hook at $GUARD, so it cannot be asked"
cmd="gh pr comment $(printf '%q' "$url") --body-file $(printf '%q' "$folder/comment.md")"
input=$("$JQ" -n --arg c "$cmd" --arg d "$PWD" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}') \
  || fail "could not build the question for the guard"
answer=$(printf '%s' "$input" | bash "$GUARD" post-review 2>/dev/null) || fail "the guard hook failed, so this session may not post"
if [ -n "$answer" ]; then
  decision=$("$JQ" -r '.hookSpecificOutput.permissionDecision // empty' <<<"$answer" 2>/dev/null)
  [ "$decision" = deny ] || fail "the guard gave an answer this script cannot read, so it does not post"
  echo "post-review: the guard refuses this session: $("$JQ" -r '.hookSpecificOutput.permissionDecisionReason // ""' <<<"$answer")" >&2
  echo "post-review: leave $url to the coordinator's own session (review folder $folder)" >&2
  exit 5
fi

# Step 6.
gh pr comment "$url" --body-file "$folder/comment.md" || fail "gh pr comment failed for $url"
echo "posted $folder/comment.md on $url"

# Step 7: the evidence comment, on a PASS only. Any failure here is said, never fatal.
case "$first" in "Coordinator review: PASS at "*) ;; *) exit 0 ;; esac
evidence_warn() { echo "post-review: evidence: $*; the PASS comment stands, the evidence comment is missing" >&2; exit 0; }
repo=${url#https://github.com/}; repo=${repo%/pull/*}
umask 077
checks_json="$folder/evidence-checks.json"
gh pr checks "$url" --json name,state,bucket > "$checks_json" 2>/dev/null || : > "$checks_json"
python3 -I - "$HERE" "$folder" "$run" "$url" "$reviewed" "$checks_json" > "$folder/evidence.md" <<'__PY__' \
  || evidence_warn "could not build the body"
import importlib.util, json, os, re, stat, sys, time
here, folder, run, url, head, checks_file = sys.argv[1:7]
LIMIT = int(os.environ.get("EVIDENCE_LIMIT") or 64000)       # GitHub's limit is 65,536 characters
FOLD_AT = int(os.environ.get("EVIDENCE_FOLD_AT") or 20000)
def die(msg):
    print("post-review: evidence: " + msg, file=sys.stderr)
    sys.exit(1)
try:
    spec = importlib.util.spec_from_file_location("zeroe_share_scan_for_evidence",
                                                  os.path.join(here, "2026-12-12-share-scan.py"))
    scan = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(scan)
    SHAPES, HOME, HOMES_OK = scan.SECRET_SHAPES, scan.HOME_PATH, scan.PLACEHOLDER_HOMES
except Exception as exc:
    die("cannot load the share scan's secret shapes (%s), so nothing is posted" % exc.__class__.__name__)

PEM = re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(?:-----END [A-Z ]*PRIVATE KEY-----|\Z)", re.S)
CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f]")
hits = [0]
def redact(text):
    def note(what):
        hits[0] += 1
        return "[redacted: %s]" % what
    text = PEM.sub(lambda m: note("a private key"), CONTROL.sub("", text.replace("\r\n", "\n")))
    def home(m):
        if m.group(1).lower() in HOMES_OK:
            return m.group(0)
        hits[0] += 1
        return m.group(0)[:m.start(1) - m.start(0)] + "someone"
    out = []
    for line in text.split("\n"):
        for what, rx in SHAPES:
            line = rx.sub(lambda m, w=what: note(w), line)
        out.append(HOME.sub(home, line))
    return "\n".join(out)

def read(name):
    p = os.path.join(folder, name)
    try:
        st = os.lstat(p)
    except OSError:
        return None
    if not stat.S_ISREG(st.st_mode):
        return None
    with open(p, encoding="utf-8", errors="replace") as f:
        return f.read()

def fence(text):
    longest = max((len(m) for m in re.findall(r"`+", text)), default=0)
    f = "`" * max(3, longest + 1)
    return "%stext\n%s\n%s" % (f, text.rstrip("\n"), f)

def code(text):
    return "`%s`" % " ".join(text.replace("`", "'").split())[:300]

verdicts = []
for line in (read("verdicts.txt") or "").splitlines():
    r, _, v = line.partition("\t")
    if re.fullmatch(r"[a-z][a-z0-9-]{0,60}", r):
        verdicts.append((r, redact(v)))
if not verdicts:
    die("the review folder has no verdicts.txt with a reviewer in it")
reports = []
for r, v in verdicts:
    text = read(r + ".md")
    if text is None or not text.strip():
        text = "No report file for this reviewer in the review folder (%s)." % (
            "the worker's own review stood in for it, decision 76; its report lines are in the pull request description"
            if "decision 76" in v else "its verdict above says why")
    reports.append((r, v, redact(text)))

checks = []
ci = (read("ci.txt") or "").strip().splitlines()
checks.append("GitHub's checks when the review started: %s" % (code(ci[0]) if ci else "not recorded"))
try:
    rows = json.loads(open(checks_file, encoding="utf-8").read() or "null")
except (OSError, ValueError):
    rows = None
if isinstance(rows, list) and rows:
    names = ["%s %s" % (str(c.get("name") or "a check"), str(c.get("bucket") or c.get("state") or "unknown").lower())
             for c in rows if isinstance(c, dict)]
    checks.append("GitHub's checks when this was posted: %s" % code(redact("; ".join(names))))
else:
    checks.append("GitHub's checks when this was posted: none reported, or gh could not read them")
for line in (read("comment.md") or "").splitlines():
    if line.startswith("- The task's own checks"):
        checks.append(redact(line[2:]))
    elif line.startswith("- On the worker's own review"):
        checks.append(redact(line[2:]))

name = os.path.basename(folder.rstrip("/"))
def body(items, fold):
    out = ["<!-- zeroe-evidence head=%s run=%s -->" % (head, run),
           "## Evidence trail", "",
           "- Pull request: %s" % url,
           "- Reviewed head commit: `%s`" % head,
           "- Merged by: the coordinator of run `%s`. The GitHub account on the merge is the owner's until separate identities come (wave 5)." % run,
           "- Full review folder: `coordinator/%s/reviews/%s`, in the coordinator's state folder on its Mac." % (run, name),
           "- Written: %s. A second post for this head replaces this comment." % time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
           "- Redacted with the share scan's secret shapes and home paths: %s." % (hits[0] or "nothing"),
           "", "### Verdicts", ""]
    out += ["- %s: %s" % (code(r), code(v)) for r, v in verdicts]
    out += ["", "### Checks", ""] + ["- " + c for c in checks]
    out += ["", "### Reports", ""]
    for r, v, text in items:
        word = (v.split() or ["unknown"])[0].strip("():,;")[:20]
        if fold:
            out += ["<details><summary>%s: %s</summary>" % (r, re.sub(r"[^A-Za-z0-9 _-]", "", word)), "", fence(text), "", "</details>", ""]
        else:
            out += ["#### %s" % r, "", fence(text), ""]
    return "\n".join(out) + "\n"

text = body(reports, False)
if len(text) > FOLD_AT:
    text = body(reports, True)
if len(text) > LIMIT:
    room = LIMIT - len(body([(r, v, "") for r, v, _ in reports], True)) - 400 * len(reports)
    per = max(room // max(len(reports), 1), 200)
    while True:
        cut = []
        for r, v, t in reports:
            if len(t) > per:
                t = t[:per] + "\n\n[cut here: this report has %d characters; the full report is %s.md in the review folder named above, on the coordinator's Mac]" % (len(t), r)
            cut.append((r, v, t))
        text = body(cut, True)
        if len(text) <= LIMIT or per <= 200:
            break
        per -= 1000
    if len(text) > LIMIT:
        die("the body is still %d characters after cutting every report" % len(text))
for line in text.splitlines():
    for what, rx in SHAPES:
        if rx.search(line):
            die("a line still looks like %s after redaction, so nothing is posted" % what)
sys.stdout.write(text)
__PY__
[ -s "$folder/evidence.md" ] || evidence_warn "the body is empty"
"$JQ" -n --rawfile b "$folder/evidence.md" '{body: $b}' > "$folder/evidence.json" || evidence_warn "could not build the request"
me=$(gh api user --jq .login 2>/dev/null) || evidence_warn "gh could not read the signed-in account"
printf '%s' "$me" | LC_ALL=C grep -Eqx '[A-Za-z0-9-]{1,39}' || evidence_warn "the signed-in account '$me' is not a GitHub login"
# This account's comments that already carry this head's marker: the newest is edited in place.
ids=$(gh api --paginate "repos/$repo/issues/$number/comments" \
  --jq ".[] | select(((.user.login // \"\") | ascii_downcase) == \"$(printf '%s' "$me" | tr '[:upper:]' '[:lower:]')\" and ((.body // \"\") | startswith(\"<!-- zeroe-evidence head=$reviewed \"))) | .id" 2>/dev/null) \
  || evidence_warn "gh could not list the comments of $url"
id=$(printf '%s\n' "$ids" | LC_ALL=C grep -Ex '[0-9]+' | tail -n 1)
if [ -n "$id" ]; then
  link=$(gh api -X PATCH "repos/$repo/issues/comments/$id" --input "$folder/evidence.json" --jq .html_url 2>/dev/null) \
    || evidence_warn "gh could not edit evidence comment $id on $url"
  echo "evidence: replaced the evidence comment for $reviewed: $link"
else
  link=$(gh api -X POST "repos/$repo/issues/$number/comments" --input "$folder/evidence.json" --jq .html_url 2>/dev/null) \
    || evidence_warn "gh could not post the evidence comment on $url"
  echo "evidence: posted the evidence comment for $reviewed: $link"
fi
