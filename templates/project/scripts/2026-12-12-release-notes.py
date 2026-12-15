#!/usr/bin/env python3
"""Write a release's notes and its evidence note (decision 25) as Markdown, from git and gh.

It only reads: git log, git for-each-ref and gh pr view. It never tags, pushes, merges or
deploys; the person who releases does those (docs/release-checklist.md).

  python3 scripts/2026-12-12-release-notes.py [--from <tag>] [--to <ref>] [--version <name>]
      [--released-by <who>] [--repo <owner/name>] [--part notes|evidence|all]
      [--person-checks <file>] [--restore "<date> <result>"]

--from    the last release's tag. Default: the newest tag that does not point at --to.
--to      the end of the release. Default: HEAD.
--version the new release's name for the heading, such as v1.4.0. Default: "next release".
--part    which part to print. Default: all.
--restore this release's restore rehearsal, its date and result, such as "2026-01-05 passed"
          (docs/runbooks/backup.md). Default: "not recorded", so a missing rehearsal shows.

The pull requests are the ones named in the subjects of the commits in from..to: "Merge pull
request #12 from ..." or a subject ending "(#12)". A pull request into prod is the release
pull request: it is left out of the notes, and its merger is who released, unless
--released-by says otherwise. Exit 0 on success, 2 on bad input or a git failure.
"""
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

PR_IN_SUBJECT = re.compile(r"^Merge pull request #(\d+)\b|\(#(\d+)\)\s*$")
FIELDS = "number,title,url,author,baseRefName,headRefOid,mergedAt,mergedBy,reviews,comments,statusCheckRollup"
# The evidence comment the kit's post-review.sh posts beside each PASS (KIT-223): its first line.
EVIDENCE_MARK = re.compile(r"^<!-- zeroe-evidence head=([0-9a-f]{40}) run=([A-Za-z0-9_.-]{1,80}) -->")
PLACEHOLDER = "<<who released: the person who merged into prod>>"


class Refused(Exception):
    pass


def git(*args):
    try:
        out = subprocess.run(["git", *args], capture_output=True, text=True, check=False)
    except OSError as exc:
        raise Refused("git could not run (%s)." % exc.__class__.__name__)
    if out.returncode != 0:
        last = (out.stderr.strip().splitlines() or ["no message"])[-1]
        raise Refused("git %s failed: %s" % (" ".join(args), last[:200]))
    return out.stdout


def commit_of(ref):
    """The commit a ref names, or "" when it names none."""
    try:
        return git("rev-parse", "--verify", "--quiet", ref + "^{commit}").strip()
    except Refused:
        return ""


def last_tag(to_sha):
    """The newest tag (by its date) that does not point at the release's own commit."""
    rows = git("for-each-ref", "--sort=-creatordate", "--format=%(refname:short)", "refs/tags").split()
    for name in rows:
        if commit_of(name) != to_sha:
            return name
    return None


def pr_numbers(rev_range):
    seen, out = set(), []
    for subject in git("log", "--reverse", "--format=%s", rev_range).splitlines():
        m = PR_IN_SUBJECT.search(subject)
        if not m:
            continue
        n = int(m.group(1) or m.group(2))
        if n not in seen:
            seen.add(n)
            out.append((n, subject))
    return out


def gh_pr(n, repo):
    cmd = ["gh", "pr", "view", str(n), "--json", FIELDS]
    if repo:
        cmd += ["--repo", repo]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return None, "gh could not run (%s)" % exc.__class__.__name__
    if out.returncode != 0:
        return None, (out.stderr.strip().splitlines() or ["gh failed"])[-1][:200]
    try:
        return json.loads(out.stdout), None
    except ValueError:
        return None, "gh gave no JSON"


def cell(text, limit=200):
    """One table cell or list item: one line, no pipe that would split the table."""
    text = " ".join(str(text or "").split())
    return text.replace("|", "\\|")[:limit]


def login(person):
    return cell((person or {}).get("login") or "unknown", 60)


def reviews_of(pr):
    parts = []
    for r in pr.get("reviews") or []:
        state = (r.get("state") or "").upper()
        if state in ("APPROVED", "CHANGES_REQUESTED"):
            parts.append("%s %s" % (login(r.get("author")), state.lower().replace("_", " ")))
    coordinator = [c for c in pr.get("comments") or []
                   if (c.get("body") or "").lstrip().startswith("Coordinator review:")]
    if coordinator:
        last = coordinator[-1]
        first_line = (last.get("body") or "").strip().splitlines()[0]
        parts.append("%s: %s" % (login(last.get("author")), cell(first_line, 120)))
    return "; ".join(parts) or "no review found"


def checks_of(pr):
    passed, bad, waiting = 0, [], 0
    for c in pr.get("statusCheckRollup") or []:
        state = (c.get("conclusion") or c.get("state") or "").upper()
        name = cell(c.get("name") or c.get("context") or "a check", 60)
        if state in ("SUCCESS", "NEUTRAL", "SKIPPED"):
            passed += 1
        elif state in ("", "PENDING", "QUEUED", "IN_PROGRESS", "EXPECTED", "WAITING", "REQUESTED"):
            waiting += 1
        else:
            bad.append("%s %s" % (name, state.lower()))
    if not (passed or bad or waiting):
        return "no checks"
    out = ["%d passed" % passed]
    if bad:
        out.append("failed: " + ", ".join(bad))
    if waiting:
        out.append("%d not finished" % waiting)
    return "; ".join(out)


def evidence_lines(n, pr):
    """One line per evidence comment on the pull request, oldest first, the merged head marked."""
    merged_head = (pr.get("headRefOid") or "").lower()
    out = []
    for c in pr.get("comments") or []:
        m = EVIDENCE_MARK.match((c.get("body") or "").lstrip())
        if not m:
            continue
        head, run = m.group(1), m.group(2)
        which = "the merged head" if head == merged_head else "not the merged head"
        link = cell(c.get("url"), 200)
        shown = "[evidence for %s](%s)" % (head[:12], link) if link else "evidence for %s" % head[:12]
        out.append("- #%d: %s, %s; run %s; posted by %s" % (n, shown, which, cell(run, 80), login(c.get("author"))))
    return out or ["- #%d: no evidence comment found" % n]


def open_person_checks(path):
    """Rows of docs/person-checks.md with an empty Done cell, skipping the template's example row."""
    p = Path(path)
    if not p.is_file():
        return None
    header, rows = None, []
    for line in p.read_text(encoding="utf-8", errors="replace").splitlines():
        if not line.strip().startswith("|"):
            header = None  # the table ended
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if header is None:
            low = [c.lower() for c in cells]
            if "check" in low and "done" in low:
                header = low
            continue
        if set("".join(cells)) <= set("-: "):
            continue
        row = dict(zip(header, cells + [""] * len(header)))
        if row.get("done") or "<<" in row.get("check", ""):
            continue
        rows.append(row)
    return rows


def main(argv):
    ap = argparse.ArgumentParser(description="Release notes and evidence note, read-only.")
    ap.add_argument("--from", dest="from_ref")
    ap.add_argument("--to", dest="to_ref", default="HEAD")
    ap.add_argument("--version", default="next release")
    ap.add_argument("--released-by", dest="released_by")
    ap.add_argument("--repo")
    ap.add_argument("--part", choices=("notes", "evidence", "all"), default="all")
    ap.add_argument("--person-checks", dest="person_checks", default="docs/person-checks.md")
    ap.add_argument("--restore")
    a = ap.parse_args(argv)
    if a.repo and not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", a.repo):
        raise Refused("--repo must be owner/name.")
    for ref in (a.from_ref, a.to_ref):
        if ref is not None and (not ref or ref.startswith("-")):
            raise Refused("A ref must not be empty or start with '-'.")

    to_sha = commit_of(a.to_ref)
    if not to_sha:
        raise Refused("--to %s is not a commit." % a.to_ref)
    from_ref = a.from_ref or last_tag(to_sha)
    if from_ref and not commit_of(from_ref):
        raise Refused("--from %s is not a commit." % from_ref)
    rev_range = "%s..%s" % (from_ref, to_sha) if from_ref else to_sha
    since = from_ref or "the first commit"

    prs, release_pr = [], None
    for n, subject in pr_numbers(rev_range):
        data, err = gh_pr(n, a.repo)
        entry = {"n": n, "subject": subject, "data": data, "err": err}
        if data and data.get("baseRefName") == "prod":
            release_pr = entry
        else:
            prs.append(entry)

    released_by = a.released_by
    if not released_by and release_pr:
        released_by = login(release_pr["data"].get("mergedBy"))
    released_by = cell(released_by or PLACEHOLDER, 80)

    out = ["# Release %s" % cell(a.version, 60), ""]
    if a.part in ("notes", "all"):
        out += ["## Release notes", "", "Changes since %s (%d pull requests):" % (cell(since, 60), len(prs))]
        for e in prs:
            title = e["data"].get("title") if e["data"] else e["subject"]
            out.append("- %s (#%d)" % (cell(title), e["n"]))
        if not prs:
            out.append("- No merged pull requests found.")
        checks = open_person_checks(a.person_checks)
        out += ["", "Open person checks:"]
        if checks is None:
            out.append("- No person-checks file at %s." % cell(a.person_checks, 120))
        elif not checks:
            out.append("- None.")
        for r in checks or []:
            blocks = " **Blocks release.**" if r.get("blocks release", "").lower().startswith("y") else ""
            out.append("- %s (owner %s, due %s).%s" % (cell(r.get("check")), cell(r.get("owner") or "none", 60),
                                                       cell(r.get("due") or "none", 20), blocks))
        out.append("")
    if a.part in ("evidence", "all"):
        out += ["## Evidence note", "",
                "- Release: %s, commits %s..%s" % (cell(a.version, 60), cell(since, 60), to_sha[:12]),
                "- Released by: %s" % released_by,
                "- Restore rehearsal: %s" % (cell(a.restore, 120) or "not recorded")]
        if release_pr:
            d = release_pr["data"]
            out.append("- Release pull request: [#%d %s](%s), merged %s by %s; checks: %s" % (
                release_pr["n"], cell(d.get("title")), cell(d.get("url"), 200), cell(d.get("mergedAt"), 30),
                login(d.get("mergedBy")), checks_of(d)))
        else:
            out.append("- Release pull request: none found in the range.")
        out += ["", "| Pull request | Author | Merged | Reviews | Checks |", "|---|---|---|---|---|"]
        for e in prs:
            d = e["data"]
            if not d:
                out.append("| #%d %s | could not read: %s | | | |" % (e["n"], cell(e["subject"]), cell(e["err"])))
                continue
            out.append("| [#%d %s](%s) | %s | %s by %s | %s | %s |" % (
                e["n"], cell(d.get("title")), cell(d.get("url"), 200), login(d.get("author")),
                cell(d.get("mergedAt"), 30), login(d.get("mergedBy")), reviews_of(d), checks_of(d)))
        if not prs:
            out.append("| none | | | | |")
        # The coordinator's evidence comments (KIT-223): each review's full reports and checks,
        # kept on the pull request itself. Listed, never copied: the reports stay where they are.
        out += ["", "Evidence comments (the full review record on each pull request):"]
        for e in prs:
            if e["data"]:
                out += evidence_lines(e["n"], e["data"])
            else:
                out.append("- #%d: could not read the pull request" % e["n"])
        if not prs:
            out.append("- None.")
        out.append("")
    sys.stdout.write("\n".join(out))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Refused as exc:
        print("REFUSED: %s" % exc, file=sys.stderr)
        sys.exit(2)
