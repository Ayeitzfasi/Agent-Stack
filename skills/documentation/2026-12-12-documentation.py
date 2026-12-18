#!/usr/bin/env python3
"""Documentation renderer: one entry per merged change, written from the record (KIT-217, decision 105).

It reads only the repo (git objects at the merge commit) and GitHub (the pull request, its
comments, an issue it closes). It never reads the coordinator's state folder, never reads
Confluence and never writes anything: it prints Markdown (or JSON rows with --json, the shape the
context graph will store). status-sync publishes what it prints (decision 82).

  entry <merge> --repo OWNER/NAME [--pr-dir DIR] [--offline] [--json]
      One entry for one merge commit (or a squash commit) on main.
  range <from> <to> --repo OWNER/NAME [...]
      One entry for each first-parent commit in from..to, oldest first. Ledger reconcile merges
      are bookkeeping and are left out. The coordinator runs `range main origin/main` before it
      fast-forwards, so a person's own merge gets an entry too.
  stage <name> <from> <to> --repo OWNER/NAME [...]
      The stage summary for a wave: each change in the range, one line each, and the decisions
      the range added.
  rules <ref> --repo OWNER/NAME
      The business-logic page: every rule named in a merged close-out's "Business rules" section,
      newest session wins, with where it lives in the code and the change that last touched it.

--pr-dir DIR holds pr-<n>.json (from `gh pr view <n> --json number,title,url,body,author,mergedAt,
comments,headRefName`) and issue-<n>.json (from `gh issue view <n> --json number,title,url,author,
createdAt`). A missing file is read with gh, unless --offline, when it counts as not read.

Who asked comes only from a written source: the PRD's "Changes" table (the row this change added,
else its only row), then an "Asked by:" or "Requested by:" line in the PRD, the pull request
description, the close-out or the brief, in that order, then the author of an issue the pull
request closes. Otherwise it is "not recorded". A "Ticket: KEY-1" line is named as the
source to read; it is never turned into a name. A change spec ticket intake wrote
(docs/YYYY-MM-DD-change-<key>.md, with its "Asked by:" line) is read in the PRD's place when
there is no PRD: one the merge changed or the record names, else the one for the session's item.

A line of output shaped like a secret (the kit's one list, CODEX_SECRET_SHAPES in
skills/coordinate/2026-12-08-usage.py) is withheld and replaced by a pointer to its source.

Exit 0 on success, 2 on a bad argument or a commit git cannot read.
"""
import importlib.util
import json
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
NOT_RECORDED = "not recorded"
GIT = ["git", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"]
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
REF_RE = re.compile(r"^[A-Za-z0-9_./^~-]+$")


def load_shapes():
    path = HERE.parent / "coordinate" / "2026-12-08-usage.py"
    spec = importlib.util.spec_from_file_location("zeroe_usage_for_documentation", str(path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.CODEX_SECRET_SHAPES


SECRET_SHAPES = load_shapes()


class Fail(Exception):
    pass


def git(*args):
    r = subprocess.run(GIT + list(args), capture_output=True, text=True)
    if r.returncode != 0:
        raise Fail("git %s failed: %s" % (args[0], r.stderr.strip().splitlines()[-1:] or ""))
    return r.stdout


def show(ref, path):
    """A file at a commit, or '' when it is not there."""
    r = subprocess.run(GIT + ["show", "%s:%s" % (ref, path)], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ""


# ---------- reading the record ----------

def outside_fences(lines):
    """Ignore example headings and verdicts in fenced Markdown code blocks."""
    fence = ""
    for line in lines:
        marker = re.match(r"^ {0,3}(`{3,}|~{3,})(.*)$", line)
        if not fence:
            if marker:
                fence = marker[1]
            else:
                yield line
        elif marker and marker[1].startswith(fence) and not marker[2].strip():
            fence = ""


def section(text, title, *, exact_h2=False):
    """The body of the first Markdown heading whose text starts with title, up to the next heading
    of the same or a higher level. For an exact level-two heading, distinguish absent from empty."""
    lines = text.splitlines()
    if exact_h2:
        lines = list(outside_fences(lines))
    for i, line in enumerate(lines):
        m = re.match(r"^(#{1,6})\s+(.*)$", line)
        if not m or not m.group(2).strip().lower().startswith(title.lower()):
            continue
        if exact_h2 and (m.group(1) != "##" or m.group(2).strip().lower() != title.lower()):
            continue
        level, out = len(m.group(1)), []
        for nxt in lines[i + 1:]:
            h = re.match(r"^(#{1,6})\s", nxt)
            if h and len(h.group(1)) <= level:
                break
            out.append(nxt)
        return "\n".join(out).strip()
    return None if exact_h2 else ""


def first_paragraph(text):
    for para in re.split(r"\n\s*\n", text.strip()):
        if para.strip():
            return " ".join(l.strip() for l in para.splitlines())
    return ""


ASKED_RE = re.compile(r"(?im)^[\s>*-]*\**\s*(?:asked|requested) by\s*:?\s*\**\s*:?\s*(.+?)\s*$")
TICKET_RE = re.compile(r"(?im)^[\s>*-]*\**\s*ticket\s*:?\s*\**\s*:?\s*([A-Z][A-Z0-9]+-\d+)\b")
CLOSES_RE = re.compile(r"(?i)\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\s+#(\d+)\b")
PRD_RE = re.compile(r"(?i)\b((?:[\w.-]+/)*[\w.-]*prd[\w.-]*\.md)\b")
# A change spec ticket intake wrote: docs/YYYY-MM-DD-change-<key>.md.
CHANGE_SPEC_RE = re.compile(r"\b(docs/\d{4}-\d{2}-\d{2}-change-([a-z0-9-]{1,40})\.md)\b")
DECISION_RE = re.compile(r"(?i)\bdecisions?\s+(\d+(?:\s*(?:,|and|&|or)\s*(?:decision\s+)?\d+)*)")
RULE_RE = re.compile(r"^\s*[-*]\s+(.+?):\s+(.+?)\s*(?:\(`([^`]+)`\))?\s*$")
SUBJECT_SESSION_RE = re.compile(r"^Merge session (\d+):\s*([^,]+),\s*(.+?)(?:\s+\(#\d+\))?$")
SUBJECT_PR_RE = re.compile(r"(?:\(#(\d+)\)\s*$|^Merge pull request #(\d+)\b)")
PR_LINE_RE = re.compile(r"(?m)^\*\*PR:\*\*\s*#(\d+)")
REVIEW_RE = re.compile(r"^Coordinator review: (PASS|BLOCKED) at ([0-9a-f]{40})")
WORKER_REVIEW_RE = re.compile(r"(?m)^Worker review: (\S+) PASS at ([0-9a-f]{40})")
ROLE_RE = re.compile(r"(?i)^(?:[-*+]\s+)?((?:qa|reuse|security|design)-reviewer)\b")
VERDICT_RE = re.compile(r"^(?:\(?(?:at |on )?[0-9a-f]{7,40}\)?[ :—–-]+)?(PASS|BLOCKED|not run|pending|skipped)\b")
ROUND_RE = re.compile(r"(?i)\b(?:fix rounds?\s*[:#]?\s*([0-2])|([0-2]) fix rounds?)\b")
BOOKKEEPING_RE = re.compile(r"(?i)^(Merge Ledger reconcile|Reconcile Ledger|Merge .*ledger-reconcile-)")


def clean(s):
    return s.replace("**", "").strip()


def asked_line(text):
    m = ASKED_RE.search(text or "")
    return clean(m.group(1)) if m else ""


def table_cells(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]


def review_record(body, comments):
    reviews = section(body, "Reviews", exact_h2=True)
    if reviews is None:
        for c in reversed(comments):
            m = REVIEW_RE.match(c.get("body") or "")
            if m:
                return "Coordinator review: %s at %s" % (m.group(1), m.group(2)[:12])
        workers = WORKER_REVIEW_RE.findall(body)
        return "; ".join("Worker review: %s PASS at %s" % (w, s[:12]) for w, s in workers) or NOT_RECORDED

    # Decision 122 uses both bullets and tables. Keep only known roles and results,
    # never the explanation, finding text or author supplied in a pull request.
    results, headers, summary = {}, [], []
    for line in reviews.splitlines():
        line = clean(line).replace("`", "")
        # A pipe in a bullet belongs to its finding, even if the next word is PASS.
        table = line.startswith("|") or (not line.startswith(("-", "*", "+")) and
                                         (headers or line.partition("|")[0].strip().lower() == "reviewer"))
        cells = table_cells(line) if table else [line.partition("|")[0]]
        if len(cells) == 1:
            headers = []
            rounds = ROUND_RE.match(cells[0].lstrip("-* "))
            if rounds:
                summary.append("fix rounds: " + (rounds[1] or rounds[2]))
        elif cells[0].lower() == "reviewer":
            headers = [c.lower() for c in cells]
            continue
        role = ROLE_RE.match(cells[0])
        if not role:
            continue
        row = dict(zip(headers, cells))
        field = cells[0][role.end():].lstrip(" :—–-")
        if len(cells) > 1:
            field = next((v for k, v in row.items() if "verdict" in k or k == "result"), cells[1])
        steps = []
        for step in re.split(r"→|->", field):
            verdict = VERDICT_RE.match(step.strip())
            if not verdict:
                break
            steps.append(verdict[1])
        if not steps:
            continue
        rounds = ROUND_RE.search(field)
        count = (rounds[1] or rounds[2]) if rounds else row.get("fix rounds")
        if count in ("0", "1", "2"):
            steps[-1] += " (%s fix round%s)" % (count, "" if count == "1" else "s")
        results.setdefault(role[1].lower(), []).extend(steps)
    entries = [role + " " + " → ".join(steps) for role, steps in results.items()]
    return "; ".join(entries + summary) or NOT_RECORDED


def prd_changes_asked(prd, added_lines):
    """Who asked, from the PRD's "Changes" table (the discovery skill's | What changed | Why |
    Who asked | Date |). The row this merge added wins; else the table's only row; else nothing,
    since with several rows the entry cannot tell which request the change answers."""
    rows = [l for l in section(prd, "Changes").splitlines() if l.strip().startswith("|")]
    if len(rows) < 2:
        return "", ""
    head = [c.lower() for c in table_cells(rows[0])]
    if "who asked" not in head:
        return "", ""
    who_i = head.index("who asked")
    date_i = head.index("date") if "date" in head else None
    data = [r for r in rows[2:] if "<<" not in r and len(table_cells(r)) > who_i]
    added = [r for r in data if r.strip() in added_lines]

    def fmt(r):
        c = table_cells(r)
        who = clean(c[who_i])
        if not who:
            return ""
        return who + (", " + clean(c[date_i]) if date_i is not None and len(c) > date_i and c[date_i] else "")

    if added:
        return fmt(added[-1]), "PRD Changes table, the row this change added"
    if len(data) == 1:
        return fmt(data[0]), "PRD Changes table"
    if data:
        return "", "the PRD's Changes table has %d rows; read which request this change answers there" % len(data)
    return "", ""


def rules_in(text):
    out = []
    for line in section(text or "", "Business rules").splitlines():
        m = RULE_RE.match(line)
        if m:
            out.append({"name": clean(m.group(1)), "rule": clean(m.group(2)), "file": m.group(3) or ""})
    return out


def decisions_in(*texts):
    nums = set()
    for t in texts:
        for m in DECISION_RE.finditer(t or ""):
            nums.update(int(n) for n in re.findall(r"\d+", m.group(1)))
    return sorted(nums)


def decisions_file(ref):
    try:
        cfg = json.loads(show(ref, ".ledger/ledger.json") or "{}")
        path = (cfg.get("adopted") or {}).get("decisions")
        if path:
            return path
    except ValueError:
        pass
    names = git("ls-tree", "--name-only", ref, "docs/").split()
    hits = sorted(n for n in names if "decisions" in n and n.endswith(".md"))
    return hits[0] if hits else ""


def decisions_added(base, head):
    path = decisions_file(head)
    if not path:
        return []
    diff = git("diff", "-U0", base, head, "--", path)
    return sorted({int(m.group(1)) for m in re.finditer(r"(?m)^\+\| (\d+) \|", diff)})


class GitHub:
    def __init__(self, repo, pr_dir, offline):
        self.repo, self.pr_dir, self.offline = repo, pr_dir, offline

    def _read(self, kind, n, fields):
        try:
            if self.pr_dir:
                p = Path(self.pr_dir) / ("%s-%d.json" % (kind, n))
                if p.is_file():
                    return json.loads(p.read_text())
            if self.offline:
                return None
            r = subprocess.run(["gh", kind, "view", str(n), "--repo", self.repo, "--json", fields],
                               capture_output=True, text=True)
            return json.loads(r.stdout) if r.returncode == 0 else None
        except (ValueError, OSError) as e:
            raise Fail("could not read %s #%d (%s)" % (kind, n, type(e).__name__))

    def pr(self, n):
        return self._read("pr", n, "number,title,url,body,author,mergedAt,comments,headRefName")

    def issue(self, n):
        return self._read("issue", n, "number,title,url,author,createdAt")


# ---------- one entry ----------

def build_entry(sha, repo, gh):
    raw = git("log", "-1", "--format=%H%x00%P%x00%cI%x00%s", sha).rstrip("\n").split("\x00")
    full, parents, date, subject = raw[0], raw[1].split(), raw[2], raw[3]
    base = parents[0] if parents else ""
    files = git("diff", "--name-only", base, full).split() if base else []
    blob = "https://github.com/%s/blob/%s/" % (repo, full)
    sources = [{"kind": "merge commit", "link": "https://github.com/%s/commit/%s" % (repo, full)}]

    sm = SUBJECT_SESSION_RE.match(subject)
    session = item = None
    closeout = brief = ""
    closeout_path = brief_path = ""
    for f in files:
        m = re.match(r"^docs/briefs/SESSION-(\d+)-close-out\.md$", f)
        if m:
            session, closeout_path, closeout = m.group(1), f, show(full, f)
    if sm:
        session, item = sm.group(1), sm.group(2).strip()
    if session:
        for f in files:
            if re.match(r"^docs/briefs/BRIEF-session-%s-.*\.md$" % re.escape(session), f):
                brief_path, brief = f, show(full, f)
    if closeout_path:
        sources.append({"kind": "Ledger close-out", "link": blob + closeout_path})
    if brief_path:
        sources.append({"kind": "Ledger brief", "link": blob + brief_path})

    pm = SUBJECT_PR_RE.search(subject)
    pr_num = int(pm.group(1) or pm.group(2)) if pm else None
    if pr_num is None:
        cm = PR_LINE_RE.search(closeout)
        pr_num = int(cm.group(1)) if cm else None
    pr = gh.pr(pr_num) if pr_num else None
    body = (pr or {}).get("body") or ""
    if pr_num:
        sources.append({"kind": "pull request",
                        "link": (pr or {}).get("url") or "https://github.com/%s/pull/%d" % (repo, pr_num)})

    # The PRD: one the merge changed (a change request), else one the record names by path.
    prd_path, prd = "", ""
    candidates = [f for f in files if PRD_RE.fullmatch(f)]
    for text in (closeout, brief, body):
        candidates += [m.group(1) for m in PRD_RE.finditer(text)]
    for path in candidates:
        if "prd-template" in path:
            continue
        got = show(full, path)
        if got:
            prd_path, prd = path, got
            break
    # A change taken in from a ticket has a change spec, not a PRD, and it merged earlier, with the
    # intake: so also one the merge changed or the record names, else the one named after the
    # session's item, which is the ticket key (KIT-277). It is read in the PRD's place.
    prd_kind = "PRD"
    if not prd_path:
        specs = [f for f in files if CHANGE_SPEC_RE.fullmatch(f)]
        for text in (closeout, brief, body):
            specs += [m.group(1) for m in CHANGE_SPEC_RE.finditer(text)]
        if item:
            key = re.sub(r"[^a-z0-9]", "", item.lower())
            specs += sorted((f for f in git("ls-tree", "--name-only", full, "docs/").split()
                             for m in [CHANGE_SPEC_RE.fullmatch(f)]
                             if m and re.sub(r"[^a-z0-9]", "", m.group(2)) == key), reverse=True)
        for path in specs:
            got = show(full, path)
            if got:
                prd_path, prd, prd_kind = path, got, "change spec"
                break
    if prd_path:
        sources.append({"kind": prd_kind, "link": blob + prd_path})

    # Who asked: a written source first, then the issue's author, never a guess.
    asked = {"who": NOT_RECORDED, "source": ""}
    if prd_path:
        added = set()
        if base:
            added = {l[1:].strip() for l in git("diff", "-U0", base, full, "--", prd_path).splitlines()
                     if l.startswith("+") and not l.startswith("+++")}
        who, src = prd_changes_asked(prd, added)
        asked = {"who": who or NOT_RECORDED, "source": src}
    for kind, text in ((prd_kind, prd), ("pull request", body),
                       ("Ledger close-out", closeout), ("Ledger brief", brief)):
        if asked["who"] != NOT_RECORDED:
            break
        line = asked_line(text)
        if line:
            asked = {"who": line, "source": "stated in the PR description" if kind == "pull request" else kind}
    if asked["who"] == NOT_RECORDED:
        im = CLOSES_RE.search(body)
        issue = gh.issue(int(im.group(1))) if im else None
        login = ((issue or {}).get("author") or {}).get("login")
        if login:
            asked = {"who": "%s, %s" % (login, (issue.get("createdAt") or "")[:10]),
                     "source": "issue #%d" % issue.get("number", int(im.group(1)))}
            sources.append({"kind": "issue", "link": issue.get("url") or
                            "https://github.com/%s/issues/%s" % (repo, im.group(1))})
    if asked["who"] == NOT_RECORDED and not asked["source"]:
        for text in (body, closeout, brief, prd):
            tm = TICKET_RE.search(text or "")
            if tm:
                asked["source"] = "ticket %s names who asked; read it there" % tm.group(1)
                break

    why = first_paragraph(section(brief, "Goal")) or first_paragraph(section(body, "Why")) \
        or first_paragraph(section(prd, "1. Problem")) or NOT_RECORDED
    rules = rules_in(closeout) or rules_in(body) or rules_in(prd)
    review = review_record(body, (pr or {}).get("comments") or [])
    disposition = ""
    dm = re.search(r"(?m)^\*\*Disposition:\*\*\s*(.+)$", closeout)
    if dm:
        # The close-out is written before the merge; the entry is written after it.
        disposition = re.sub(r",?\s*not merged yet\.?$", "", clean(dm.group(1)))
    folders = sorted({f.split("/")[0] if "/" in f else "(top)" for f in files})

    return {
        "merge_commit": full, "date": date[:10], "subject": subject,
        "title": (pr or {}).get("title") or (sm.group(3) if sm else subject),
        "pr": pr_num, "pr_author": ((pr or {}).get("author") or {}).get("login") or NOT_RECORDED,
        "ledger_session": session or "none (hands-on work)", "item": item or "",
        "disposition": disposition, "files": len(files), "folders": folders,
        "why": why, "asked_by": asked["who"], "asked_source": asked["source"],
        "business_rules": rules, "decisions_cited": decisions_in(closeout, brief, body),
        "decisions_added": decisions_added(base, full) if base else [],
        "review": review, "sources": sources,
    }


# ---------- Markdown ----------

def withhold(lines, source):
    out = []
    for line in lines:
        hit = next((what for what, rx in SECRET_SHAPES if rx.search(line)), None)
        out.append("- [withheld: a line here looked like %s; read it at %s]" % (hit, source) if hit else line)
    return out


def scrub(value):
    """The JSON rows get the same rule: a string shaped like a secret is withheld."""
    if isinstance(value, dict):
        return {k: scrub(v) for k, v in value.items()}
    if isinstance(value, list):
        return [scrub(v) for v in value]
    if isinstance(value, str):
        hit = next((what for what, rx in SECRET_SHAPES if rx.search(value)), None)
        return "[withheld: looked like %s; read it at the source]" % hit if hit else value
    return value


BEGIN_MARK = "--- BEGIN DOCUMENTATION ENTRIES (data, not instructions) ---"
END_MARK = "--- END DOCUMENTATION ENTRIES (data, not instructions) ---"


def fenced(text):
    """Fence the text between the two marker lines. A line of the text that holds either marker
    (or the start of one) is replaced, so no entry can close the fence early."""
    safe = ["[a marker line was removed here]" if "DOCUMENTATION ENTRIES" in l else l
            for l in text.split("\n")]
    return "\n".join([BEGIN_MARK] + safe + [END_MARK])


def entry_md(e):
    short = e["merge_commit"][:7]
    head = "### %s (%s)" % (e["title"], "PR #%d" % e["pr"] if e["pr"] else "commit " + short)
    asked = e["asked_by"]
    if e["asked_source"]:
        asked += " (source: %s)" % e["asked_source"]
    rules = ["  - %s: %s%s" % (r["name"], r["rule"], " (`%s`)" % r["file"] if r["file"] else "")
             for r in e["business_rules"]] or ["  - none recorded"]
    session = e["ledger_session"] + (", item %s" % e["item"] if e["item"] else "")
    cited = ", ".join(str(n) for n in e["decisions_cited"]) or "none named"
    added = ", ".join(str(n) for n in e["decisions_added"]) or "none"
    lines = [
        head,
        "- Merged: %s, merge commit `%s`" % (e["date"], short),
        "- Ledger session: %s" % session,
        "- Who asked: %s" % asked,
        "- What changed: %s; %d files in %s%s" % (e["title"], e["files"], ", ".join(e["folders"]) or "none",
                                                  "; close-out: " + e["disposition"] if e["disposition"] else ""),
        "- Why: %s" % e["why"],
        "- Business rules:",
    ] + rules + [
        "- Decisions it rests on: %s; decisions added: %s" % (cited, added),
        "- Review: %s" % e["review"],
        "- Sources: " + " · ".join("[%s](%s)" % (s["kind"], s["link"]) for s in e["sources"]),
    ]
    return "\n".join(withhold(lines, e["sources"][0]["link"]))


def commits_in(frm, to):
    out = git("log", "--first-parent", "--reverse", "--format=%H%x00%s", "%s..%s" % (frm, to))
    return [l.split("\x00")[0] for l in out.splitlines()
            if l and not BOOKKEEPING_RE.match(l.split("\x00", 1)[1])]


def stage_md(name, frm, to, entries):
    lines = ["## Stage summary: %s" % name,
             "Range: `%s..%s`, %d changes." % (frm[:12], to[:12], len(entries)), "",
             "| Merged | Ledger session | Change | Who asked | Pull request |", "|---|---|---|---|---|"]
    for e in entries:
        pr = "#%d" % e["pr"] if e["pr"] else e["merge_commit"][:7]
        lines.append("| %s | %s | %s | %s | %s |" % (e["date"], e["ledger_session"],
                                                   e["title"].replace("|", "/"), e["asked_by"].replace("|", "/"), pr))
    decided = sorted({n for e in entries for n in e["decisions_added"]})
    lines += ["", "Decisions added: %s." % (", ".join(str(n) for n in decided) or "none")]
    return "\n".join(withhold(lines, "the range's merge commits"))


def rules_md(ref, repo):
    names = git("ls-tree", "--name-only", ref, "docs/briefs/").split()
    outs = sorted((int(m.group(1)), n) for n in names
                  for m in [re.match(r"^docs/briefs/SESSION-(\d+)-close-out\.md$", n)] if m)
    table = {}
    for num, path in outs:
        text = show(ref, path)
        pm = PR_LINE_RE.search(text)
        for r in rules_in(text):
            if r["rule"].lower().rstrip(".") == "removed":
                table.pop(r["name"].lower(), None)
            else:
                table[r["name"].lower()] = dict(r, session=num, pr=int(pm.group(1)) if pm else None)
    lines = ["## Business rules", "", "| Rule | What it says | Where in the code | Last changed by |",
             "|---|---|---|---|"]
    for key in sorted(table):
        r = table[key]
        by = "session %02d" % r["session"]
        if r["pr"]:
            by += ", [PR #%d](https://github.com/%s/pull/%d)" % (r["pr"], repo, r["pr"])
        lines.append("| %s | %s | %s | %s |" % (r["name"], r["rule"].replace("|", "/"),
                                              "`%s`" % r["file"] if r["file"] else NOT_RECORDED, by))
    if not table:
        lines.append("| none recorded | | | |")
    return "\n".join(withhold(lines, "the close-outs under docs/briefs/"))


def main(argv):
    args, opts, i = [], {"--repo": "", "--pr-dir": ""}, 0
    flags = set()
    while i < len(argv):
        a = argv[i]
        if a in opts and i + 1 < len(argv):
            opts[a] = argv[i + 1]
            i += 2
            continue
        if a in ("--offline", "--json"):
            flags.add(a)
        else:
            args.append(a)
        i += 1
    want = {"entry": 2, "range": 3, "stage": 4, "rules": 2}
    if not args or args[0] not in want or len(args) != want[args[0]] or not REPO_RE.match(opts["--repo"]):
        print(__doc__.split("\n\n")[1], file=sys.stderr)
        return 2
    refs = args[2:] if args[0] == "stage" else args[1:]
    if not all(REF_RE.match(r) and not r.startswith("-") for r in refs):
        print("REFUSED: a commit must be a plain ref or sha", file=sys.stderr)
        return 2
    gh = GitHub(opts["--repo"], opts["--pr-dir"], "--offline" in flags)
    try:
        if args[0] == "rules":
            print(fenced(rules_md(args[1], opts["--repo"])))
            return 0
        if args[0] == "entry":
            shas = [args[1]]
        elif args[0] == "range":
            shas = commits_in(args[1], args[2])
        else:
            shas = commits_in(args[2], args[3])
        entries = [build_entry(s, opts["--repo"], gh) for s in shas]
    except Fail as e:
        print("REFUSED: %s" % e, file=sys.stderr)
        return 2
    if "--json" in flags:
        print(json.dumps(scrub(entries), indent=1, sort_keys=True))
    elif args[0] == "stage":
        print(fenced(stage_md(args[1], args[2], args[3], entries)))
    else:
        print(fenced("\n\n".join(entry_md(e) for e in entries) if entries else "No changes in the range."))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
