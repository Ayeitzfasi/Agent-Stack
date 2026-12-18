#!/bin/bash
# Who merges this pull request: the coordinator or the owner? (decisions 23, 36 and 51)
#
#   skills/coordinate/2026-12-06-merge-check.sh <pull request URL>
#
# Prints one line: "coordinator: <reason>" or "owner: <reason>". Exit 0 either way; exit 2 only
# for a missing argument. Anything it cannot tell goes to the owner, the person who owns the loop
# (owner.name in the profile, decision 69).
#
# Run before every merge after green CI (decision 115), including rules and workflow changes.
# The answer is owner when:
#   - the pull request targets prod, or anything but main;
#   - it is not open;
#   - it comes from a fork, or gh does not say it does not (the fork field is read as the guard
#     reads it: anything but false goes to the owner);
#   - it changes a workflow (any path containing .github/workflows/, old names of renamed files
#     too) in one of the ways the plan task "Let the coordinator merge workflow changes" lists,
#     the one list of them (decision 51):
#       - it adds or changes a deploy job, or reaches prod: a changed job that names deploy,
#         publish, release, an environment, prod, production or a deploy tool (wrangler, vercel,
#         netlify and the like); or a change outside the jobs that names deploy, prod or
#         production, or that sits in a file with such a job. KIT-706 excepts adding the exact starter
#         deploy placeholder and, for a new starter file, its exact workflow header;
#       - it adds a secret: an added line that can reach one: a ${{ }} expression naming the
#         secrets context in any form, a secrets: key (secrets: inherit or a map, or the explicit
#         key form "? secrets" / ": inherit"), github.token or GITHUB_TOKEN, the github context's
#         token in any other form (github['token'], github.*, toJSON(github)), or an unclosed ${{
#         (unclear). Expressions are read on the whole line, comments and block scalars included
#         (a # there is content), and across lines from the file at the head commit, so a changed
#         middle line of a multi-line expression counts (KIT-187, KIT-171, KIT-172). The bare word
#         secret or secrets in a name:, a run: text or a comment does not count (KIT-148);
#       - it widens a token's permissions: an added line granting write, or a removed
#         permissions line, which leaves the wider default;
#       - it adds a pull_request_target trigger;
#       - it adds a third-party action (one not under actions/ or github/) not pinned to a full
#         40-character commit SHA, or a docker:// action not pinned to a sha256 digest;
#       - it is unclear: the diff or the file cannot be read, the file is added by a rename,
#         removed or moved out of .github/workflows/, its jobs cannot be found, or a line cannot
#         be placed in a job;
#   - gh cannot read it or its whole file list, its URL is not exactly
#     https://github.com/<owner>/<name>/pull/<number> for a repo a coordinator run records, or gh
#     answers for a different URL. Every run under the state folder is looked at, not only the
#     run that asked (one run per project, decision 52); a coordinator answer names the run.
#
# It only reads: gh pr view and gh api GET (the file list with its diff, and each changed
# workflow file at the head commit).
#
# The coordinator matches the returned head against the green commit before merging.

HERE=$(cd "$(dirname "$0")" && pwd -P)
STATE_PY="$HERE/2026-12-06-round-state.py"

url=${1-}
if [ -z "$url" ]; then
  echo "usage: $0 <pull request URL>" >&2
  exit 2
fi

say() { printf '%s: %s\n' "$1" "$2"; exit 0; }

JQ=$(command -v jq || echo /usr/bin/jq)

if ! printf '%s' "$url" | LC_ALL=C grep -Eqx 'https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[0-9]+'; then
  say owner "not a pull request URL of the form https://github.com/<owner>/<name>/pull/<number>, so it cannot be checked"
fi
# One run per project (decision 52, G69): look across every run under the state folder for the one
# whose state records this pull request's repo, not only the run that asked.
if ! run_found=$(python3 -I "$STATE_PY" run-for "$url" 2>/dev/null) || [ -z "$run_found" ]; then
  say owner "its repo is not one any coordinator run records (python3 -I $STATE_PY runs lists them), so it cannot be checked; set up the project's own run with /coordinate init. This says nothing about a hands-on session, where core rule 8 applies."
fi
run_found=$(printf '%s' "$run_found" | LC_ALL=C tr -cs 'A-Za-z0-9_.-' ' ' | sed 's/ *$//; s/ /, /g')

if ! view=$(gh pr view "$url" --json number,state,baseRefName,headRefName,headRefOid,changedFiles,url,isCrossRepository 2>/dev/null); then
  say owner "gh could not read the pull request"
fi
IFS=$'\t' read -r number state base head sha changed purl cross <<<"$("$JQ" -r '[.number, .state, .baseRefName, .headRefName, .headRefOid, .changedFiles, .url, .isCrossRepository] | map(if . == null then "-" else tostring end) | @tsv' <<<"$view" 2>/dev/null)"
if [ -z "$number" ] || [ "$number" = - ] || [ -z "$purl" ] || [ "$purl" = - ]; then
  say owner "could not read the pull request's details"
fi
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
[ "$(lower "$purl")" = "$(lower "$url")" ] || say owner "gh answered for a different pull request than the one asked about"

[ "$base" = prod ] && say owner "it targets prod: a release, which only a person merges"
[ "$base" = main ] || say owner "it targets '$base', and agents merge only into main"
[ "$state" = OPEN ] || say owner "it is $state, not open"
# Read as the guard reads it: only false lets it through; true, missing or anything else goes to the owner.
[ "$cross" = false ] || say owner "it comes from a fork, or gh did not say it does not, so it is not a worker's branch"

printf '%s' "$sha" | LC_ALL=C grep -Eqx '[0-9a-fA-F]{40}' || say owner "could not read the pull request's head commit, so a workflow change cannot be checked"

rest=${purl#*://}; host=${rest%%/*}; rest=${rest#*/}; owner=${rest%%/*}; rest=${rest#*/}; name=${rest%%/*}
# One JSON object per line per changed file: its name, its old name if renamed, its status,
# its size of change and its diff (GitHub leaves the diff out when it is too large).
if ! files=$(gh api --paginate --hostname "$host" "repos/$owner/$name/pulls/$number/files" --jq '.[] | {filename, previous_filename, status, changes, patch} | tojson' 2>/dev/null); then
  say owner "gh could not read the list of changed files"
fi
count=$(printf '%s\n' "$files" | grep -c .)
[ "$count" = "$changed" ] || say owner "read $count of its $changed changed files, so a workflow change cannot be checked"

# Workflow files (decision 51): the coordinator merges a workflow change unless it is one of the
# kinds listed at the top. The analysis reads only; it asks gh for each changed workflow file at
# the head commit, to tell which job each changed line belongs to.
IFS= read -r -d '' WF_PY <<'PY'
import json, re, subprocess, sys
from pathlib import Path
from urllib.parse import quote

host, owner, name, head = sys.argv[1:5]
STARTER = '.github/workflows/2026-12-06-checks-and-release.yml'
TEMPLATE = 'templates/project/' + STARTER
WF = re.compile(r'\.github/workflows/', re.I)
FIRST_PARTY = ('actions', 'github')
DEPLOY_JOB = re.compile(r'deploy|publish|release|\benvironment\s*:|\bprod(uction)?\b|wrangler|vercel|netlify'
                        r'|firebase|flyctl|heroku|docker\s+push|\baws\s|gcloud|kubectl|\bhelm\b|terraform', re.I)
DEPLOY_TOP = re.compile(r'deploy|\bprod(uction)?\b', re.I)
# A line that can reach a secret (KIT-148): the token by name, a secrets: key, or the secrets
# context. The bare word in a name: or run: text does not count; anything unclear does.
TOKEN = re.compile(r'\bgithub\.token\b|\bGITHUB_TOKEN\b', re.I)
SECRETS_KEY = re.compile(r'''(^|[\s{,\[-])["']?secrets["']?\s*:''', re.I)
SECRETS_REF = re.compile(r'\bsecrets\s*(\.\s*[A-Za-z_*]|\[)|[(,]\s*secrets\b', re.I)
SECRETS_WORD = re.compile(r'\bsecrets\b', re.I)

# The github context's token in any other form (KIT-171): github['token'] or github["token"] with
# any spacing and case, github[<anything not a plain quoted name>], github.* (every value), and
# the github context passed whole, as in toJSON(github) or toJson( github ).
GH_TOKEN_EXPR = re.compile(r'''(?<![\w.-])github\s*(\.\s*(token\b|\*)'''
                           r'''|\[\s*['"]\s*token\s*['"]\s*\]'''
                           r'''|\[(?!\s*['"]\s*[A-Za-z0-9_-]+\s*['"]\s*\]))''', re.I)
GH_WHOLE = re.compile(r'(?<![\w.-])github(?!\s*[.\[\w-])', re.I)
STRINGS = re.compile(r"'(?:[^']|'')*'")
# YAML's explicit key form (KIT-172): "? key" on one line, ": value" on a later one.
EXPLICIT_KEY = re.compile(r'^(\s*(?:-\s+)?)\?(\s|$)')
EXPLICIT_VALUE = re.compile(r'^\s*(?:-\s+)?:(\s|$)')

def reaches_token(expr):
    """True when the text of an expression can reach the github context's token."""
    return bool(TOKEN.search(expr) or GH_TOKEN_EXPR.search(expr)
                or GH_WHOLE.search(STRINGS.sub("''", expr)))

def line_reaches(c):
    """True when one line, read alone, names a secret or the token in an expression, or cannot be
    read clearly: an unclosed ${{, a }} closing an earlier line's expression next to the word
    secrets, or an expression with a quote left open."""
    rest = c
    while True:
        o, e = rest.find('${{'), rest.find('}}')
        if o < 0:
            # A closing }} with no opening on this line: the end of an expression begun earlier.
            return e >= 0 and bool(SECRETS_WORD.search(c))
        if 0 <= e < o and SECRETS_WORD.search(c):
            return True
        e = rest.find('}}', o + 3)
        if e < 0:
            return True                     # an unclosed ${{: unclear
        expr = rest[o + 3:e]
        if SECRETS_WORD.search(expr) or expr.count("'") % 2 or reaches_token(expr):
            return True                     # names secrets or the token, or a quote left open
        rest = rest[e + 2:]

def expressions(lines):
    """Each ${{ }} expression in the file at head, read across lines and comments, with quotes
    kept so a }} inside a string does not close it: (its text, the lines it spans, closed)."""
    found, cur, start, quote = [], None, 0, False
    for i, line in enumerate(lines):
        j = 0
        while j < len(line):
            if cur is None:
                if line.startswith('${{', j):
                    cur, start, quote = [], i, False
                    j += 3
                else:
                    j += 1
                continue
            ch = line[j]
            if quote:
                quote = ch != "'"
            elif ch == "'":
                quote = True
            elif line.startswith('}}', j):
                found.append((''.join(cur), range(start, i + 1), True))
                cur = None
                j += 2
                continue
            cur.append(ch)
            j += 1
        if cur is not None:
            cur.append('\n')
    if cur is not None:
        found.append((''.join(cur), range(start, len(lines)), False))
    return found

def explicit_keys(lines):
    """Each explicit key in the file at head: the lines from its "? key" to the end of its
    ": value" at the same column."""
    spans = []
    for i, l in enumerate(lines):
        m = EXPLICIT_KEY.match(code(l))
        if not m:
            continue
        k, end, valued = len(m.group(1)), i, False
        for j in range(i + 1, len(lines)):
            s = lines[j].lstrip(' ')
            if not s.strip() or s.startswith('#'):
                continue
            ind = len(lines[j]) - len(s)
            if ind == k and not valued and re.match(r':(\s|$)', s):
                valued = True
            elif ind <= k:
                break
            end = j
        spans.append(range(i, end + 1))
    return spans

def adds_secret(text, i, exprs, keys, lines):
    """True when the added line text (line i of the file at head) can reach a secret or the token,
    or cannot be read clearly. Expressions are read on the whole line, comments included, and
    across lines (KIT-187, KIT-172); a secrets: key or the token's name outside an expression is
    read on the code part only, so a comment that names them does not count."""
    c = code(text)
    if TOKEN.search(c) or SECRETS_KEY.search(c) or SECRETS_REF.search(c):
        return True
    if line_reaches(text) or line_reaches(c):
        return True
    for expr, span, closed in exprs:
        if i in span and (not closed or SECRETS_WORD.search(expr) or reaches_token(expr)):
            return True
    in_key = False
    for span in keys:
        if i in span:
            in_key = True
            if SECRETS_WORD.search('\n'.join(code(lines[j]) for j in span)):
                return True
    return EXPLICIT_VALUE.match(c) is not None and not in_key  # a ": value" with no "? key": unclear
# A permission granted write: "contents: write", "permissions: write-all", "{ id-token: write }".
WRITE = re.compile(r'''(^|[\s{,])["']?[A-Za-z-]+["']?\s*:\s*["']?write(-all)?["']?\s*([,}]|$)''', re.I)
PERMS_REMOVED = re.compile(r'\bpermissions\s*:|:\s*["\']?(read|none)\b|\bread-all\b', re.I)
USES = re.compile(r'''^\s*(?:-\s+)?["']?uses["']?\s*:\s*["']?([^\s"'#]+)''')
HUNK = re.compile(r'^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@')
JOB_KEY = re.compile(r'''^["']?([A-Za-z0-9_-]+)["']?\s*:''')
TOP = object()

def to_owner(msg):
    print('owner\t' + msg)
    sys.exit(0)

def code(text):
    """The text without a YAML or shell comment, so a comment naming deploy does not count."""
    s = text.lstrip()
    if s.startswith('#'):
        return ''
    m = re.search(r'\s#', text)
    if m and '"' not in text[:m.start()] and "'" not in text[:m.start()]:
        return text[:m.start()]
    return text

def jobs_of(lines, fn):
    """For each line of the file at head: the job it belongs to, or TOP outside the jobs."""
    owners, in_jobs, job_indent, cur, seen = [], False, None, None, False
    for raw in lines:
        stripped = raw.lstrip(' ')
        if raw.startswith('\t') or stripped.startswith('\t'):
            to_owner(f'{fn} is indented with tabs, so its jobs cannot be read: unclear')
        if not stripped.strip() or stripped.startswith('#'):
            owners.append(cur if in_jobs and cur else TOP)
            continue
        indent = len(raw) - len(stripped)
        if indent == 0:
            in_jobs = re.match(r'''^["']?jobs["']?\s*:\s*(#.*)?$''', raw.rstrip()) is not None
            seen = seen or in_jobs
            cur = None
            owners.append(TOP)
            continue
        if in_jobs:
            if job_indent is None:
                job_indent = indent
            if indent == job_indent:
                m = JOB_KEY.match(stripped)
                if not m:
                    to_owner(f'a line of {fn} under jobs: is not a job name, so its jobs cannot be read: unclear')
                cur = m.group(1)
            elif indent < job_indent:
                to_owner(f'{fn} has a line under jobs: indented less than its jobs: unclear')
            owners.append(cur)
        else:
            owners.append(TOP)
    if not seen:
        to_owner(f'no jobs: block found in {fn}: unclear')
    return owners, job_indent

def workflow(raw, fn):
    # Keep the original bytes beside the text used for matching GitHub's diff.
    # Text-mode subprocess output would hide CRLF and a missing final newline.
    raw_lines = raw.splitlines(keepends=True)
    lines = [line.rstrip(b'\r\n').decode('utf-8') for line in raw_lines]
    owners, indent = jobs_of(lines, fn)
    return lines, owners, indent, raw_lines

def starter_matches(raw_lines, owners, additions, removals):
    """KIT-706: trust only the template shipped beside this checker, never the PR."""
    # A matching head alone could disable an existing deployment. Require the
    # entire job to be added, with no existing deploy lines taken out.
    if any('deploy' in near for near, _ in removals):
        return False
    if not set(additions).issuperset(i for i, job in enumerate(owners) if job == 'deploy'):
        return False

    template = Path(sys.argv[5]) / TEMPLATE
    _, expected, _, original = workflow(template.read_bytes(), TEMPLATE)

    def protected(lines, jobs):
        # Include the entire header (triggers, permissions, etc.) and every deploy
        # line, even comments and blank lines. Other jobs keep their normal checks.
        return [(job, line) for job, line in zip(jobs, lines) if job is TOP or job == 'deploy']

    reference = protected(original, expected)
    return (('deploy', b'          exit 1\n') in reference
            and protected(raw_lines, owners) == reference)

files = [json.loads(l) for l in sys.stdin if l.strip()]
names = []
for f in files:
    fn = f.get('filename') or ''
    prev = f.get('previous_filename') or ''
    if not (WF.search(fn) or WF.search(prev)):
        continue
    names.append(fn)
    status = f.get('status') or ''
    patch = f.get('patch')
    if not WF.search(fn):
        to_owner(f'it moves the workflow file {prev} out of .github/workflows/: unclear')
    if prev and not WF.search(prev):
        to_owner(f'it makes the workflow file {fn} by renaming {prev}, so not all of it shows as added: unclear')
    if status == 'removed':
        to_owner(f'it removes the workflow file {fn}: unclear')
    if status == 'renamed' and not patch and f.get('changes') == 0:
        continue
    if not isinstance(patch, str) or not patch:
        to_owner(f'GitHub gave no diff for {fn} (too large, or not text): unclear')
    r = subprocess.run(['gh', 'api', '--hostname', host, '-H', 'Accept: application/vnd.github.raw',
                        f'repos/{owner}/{name}/contents/{quote(fn, safe="/")}?ref={head}'],
                       capture_output=True)
    if r.returncode != 0:
        to_owner(f'gh could not read {fn} at the head commit: unclear')
    lines, owners, job_indent, raw_lines = workflow(r.stdout, fn)

    def owner_at(i):
        return owners[i] if 0 <= i < len(owners) else None

    changed_jobs, top_changed = set(), False
    added, added_at, removed = [], [], []
    new, gone = None, None
    for pl in patch.splitlines():
        m = HUNK.match(pl)
        if m:
            new = int(m.group(1))
            continue
        if new is None:
            to_owner(f'the diff of {fn} could not be read: unclear')
        if pl.startswith('+'):
            i = new - 1
            if i >= len(lines) or lines[i] != pl[1:]:
                to_owner(f'the diff of {fn} does not match the file at the head commit: unclear')
            o = owner_at(i)
            if o is None:
                to_owner(f'a changed line of {fn} could not be placed in a job: unclear')
            if o is TOP:
                top_changed = top_changed or bool(code(pl[1:]).strip())
            else:
                changed_jobs.add(o)
            added.append((o, pl[1:]))
            added_at.append(i)
            gone = None
            new += 1
        elif pl.startswith('-'):
            # A removed line sits between the line before it and the line after it, unless it is
            # part of a whole job removed: then it belongs to that job.
            t = pl[1:]
            s = t.lstrip(' ')
            ind = len(t) - len(s)
            if gone is not None and job_indent is not None and (not s.strip() or ind > job_indent):
                near = {gone}
            else:
                near = ({owner_at(new - 2), owner_at(new - 1)} - {None}) or {TOP}
                gone = None
                if job_indent is not None and ind == job_indent and TOP not in near and JOB_KEY.match(s):
                    gone = JOB_KEY.match(s).group(1)
                    near = {gone}
            for o in near:
                if o is TOP:
                    top_changed = top_changed or bool(code(pl[1:]).strip())
                else:
                    changed_jobs.add(o)
            removed.append((near, pl[1:]))
        elif pl.startswith('\\'):
            continue
        else:
            gone = None
            new += 1

    # pull_request_target, secrets, permissions and actions: from the added and removed lines.
    exprs, keys = expressions(lines), explicit_keys(lines)
    for (o, text), i in zip(added, added_at):
        c = code(text)
        if 'pull_request_target' in c:
            to_owner(f'it adds a pull_request_target trigger in {fn}')
        if adds_secret(text, i, exprs, keys, lines):
            to_owner(f'it adds a secret in {fn}: {text.strip()[:80]}')
        if WRITE.search(c.rstrip()):
            to_owner(f'it widens a token\'s permissions in {fn}: {text.strip()[:80]}')
        if re.search(r'''(^|[\s{,-])["']?uses["']?\s*:''', c):
            m = USES.match(c)
            if not m:
                to_owner(f'an added uses: line in {fn} could not be read: unclear')
            ref = m.group(1)
            if ref.startswith('./'):
                continue
            if ref.startswith('docker://'):
                if not re.search(r'@sha256:[0-9a-f]{64}$', ref):
                    to_owner(f'it adds the container action {ref} in {fn}, not pinned to a sha256 digest')
                continue
            if '@' not in ref:
                to_owner(f'it adds the action {ref} in {fn} with no version: unclear')
            path, at = ref.rsplit('@', 1)
            if path.split('/')[0].lower() in FIRST_PARTY:
                continue
            if not re.fullmatch(r'[0-9a-f]{40}', at):
                to_owner(f'it adds the third-party action {ref} in {fn}, not pinned to a full commit SHA')
    for near, text in removed:
        if PERMS_REMOVED.search(code(text)):
            to_owner(f'it removes a permissions line in {fn}, which can widen the token: {text.strip()[:80]}')

    # Deploy jobs and prod: a changed job's whole text, and any change outside the jobs.
    job_text = {}
    for o, l in zip(owners, lines):
        if o is not TOP:
            job_text.setdefault(o, []).append(code(l))
    for near, text in removed:
        for o in near:
            if o is not TOP:
                job_text.setdefault(o, []).append(code(text))
    deploy_jobs = sorted(j for j, t in job_text.items() if DEPLOY_JOB.search(j + '\n' + '\n'.join(t)))
    starter = (fn == STARTER and status in ('added', 'modified') and not prev
               and 'deploy' in changed_jobs
               and not any(TEMPLATE in (item.get('filename'), item.get('previous_filename')) for item in files)
               and starter_matches(raw_lines, owners, added_at, removed))
    for j in sorted(changed_jobs):
        if j in deploy_jobs and not (starter and j == 'deploy'):
            to_owner(f'it adds or changes the job {j} in {fn}, which deploys or reaches prod')
    # A new starter necessarily adds the prod trigger. On an existing file
    # even a change back to the starter trigger still needs a person.
    if top_changed and not (starter and status == 'added'):
        for text in [t for o, t in added if o is TOP] + [t for n, t in removed if TOP in n]:
            if DEPLOY_TOP.search(code(text)):
                to_owner(f'it changes when or where {fn} runs in a way that names deploy or prod: {text.strip()[:80]}')
        if deploy_jobs:
            to_owner(f'it changes the top of {fn}, which has the deploy or prod job {deploy_jobs[0]}')

print('coordinator\t' + ' '.join(names))
PY
if ! wf=$(printf '%s\n' "$files" | python3 -I -c "$WF_PY" "$host" "$owner" "$name" "$sha" "$HERE/../.." 2>/dev/null); then
  say owner "the workflow check could not run, so a workflow change cannot be ruled out"
fi
IFS=$'\t' read -r who why <<<"$wf"
case "$who" in
  owner) say owner "$why (decision 51: the plan task \"Let the coordinator merge workflow changes\" lists what goes to a person)" ;;
  coordinator)
    [ -n "$why" ] && say coordinator "a pull request into main from $head, run $run_found at $sha, with a workflow change that deploys nothing, reaches no prod, adds no secret, no wider permissions, no pull_request_target and no unpinned third-party action (decision 51): $why"
    say coordinator "a pull request into main from $head, run $run_found at $sha" ;;
  *) say owner "the workflow check gave no answer, so a workflow change cannot be ruled out" ;;
esac
