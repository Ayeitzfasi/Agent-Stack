#!/usr/bin/env python3
"""Time per task, measured from GitHub only (KIT-193).

    python3 -I skills/coordinate/2026-12-12-task-times.py --repo <owner>/<name> [--limit 20] [--json]
    python3 -I skills/coordinate/2026-12-12-task-times.py --repo <owner>/<name> --pr 143 [--pr 146] [--json]

For each merged pull request it prints:
  open->review  from the pull request's creation to its first "Coordinator review:" comment
  ci            from the first check run's start to the last one's end, on the head commit
  open->merge   from creation to merge
  fix rounds    the "Coordinator review: BLOCKED" comments (each one starts a fix round)
  commits       the commits on the pull request

It reads with `gh pr list` and `gh pr view --json createdAt,mergedAt,commits,comments,
statusCheckRollup` and changes nothing. A time it cannot read prints as "-". The last line is the
median of each column, for the morning summary's weekly line later (not wired into /needs-you yet).
Exit 0 on success, 1 when gh fails, 2 on wrong arguments.
"""

import argparse
import json
import re
import statistics
import subprocess
import sys
from datetime import datetime

REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
REVIEW_RE = re.compile(r"^Coordinator review: (PASS|BLOCKED)\b")
FIELDS = "number,title,createdAt,mergedAt,commits,comments,statusCheckRollup"


def gh_json(args):
    try:
        out = subprocess.run(["gh"] + args, capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired) as e:
        sys.exit("task-times: gh could not run: %s" % e)
    if out.returncode != 0:
        print("task-times: gh %s failed: %s" % (" ".join(args[:2]), out.stderr.strip()[:300]), file=sys.stderr)
        sys.exit(1)
    try:
        return json.loads(out.stdout)
    except ValueError:
        print("task-times: gh %s gave no JSON" % " ".join(args[:2]), file=sys.stderr)
        sys.exit(1)


def when(s):
    if not s or not isinstance(s, str):
        return None
    try:
        return datetime.fromisoformat(s.replace("Z", "+00:00"))
    except ValueError:
        return None


def minutes(a, b):
    if a is None or b is None or b < a:
        return None
    return round((b - a).total_seconds() / 60, 1)


def measure(pr):
    created, merged = when(pr.get("createdAt")), when(pr.get("mergedAt"))
    reviews = []
    for c in pr.get("comments") or []:
        m = REVIEW_RE.match((c.get("body") or "").lstrip())
        t = when(c.get("createdAt"))
        if m and t:
            reviews.append((t, m.group(1)))
    reviews.sort()
    starts, ends = [], []
    for r in pr.get("statusCheckRollup") or []:
        # Check runs carry startedAt and completedAt; a commit status has neither and is skipped.
        s, e = when(r.get("startedAt")), when(r.get("completedAt"))
        if s and e:
            starts.append(s)
            ends.append(e)
    return {
        "number": pr.get("number"),
        "title": pr.get("title") or "",
        "open_to_review_min": minutes(created, reviews[0][0]) if reviews else None,
        "ci_min": minutes(min(starts), max(ends)) if starts else None,
        "open_to_merge_min": minutes(created, merged),
        "fix_rounds": sum(1 for _, v in reviews if v == "BLOCKED"),
        "commits": len(pr.get("commits") or []),
    }


def fmt(v):
    return "-" if v is None else ("%g" % v)


def median(rows, key):
    vals = [r[key] for r in rows if r[key] is not None]
    return round(statistics.median(vals), 1) if vals else None


def main():
    ap = argparse.ArgumentParser(description="Time per task from GitHub, per merged pull request.")
    ap.add_argument("--repo", required=True)
    ap.add_argument("--limit", type=int, default=20)
    ap.add_argument("--pr", type=int, action="append", default=[])
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    if not REPO_RE.match(a.repo):
        ap.error("--repo must be OWNER/NAME")
    if not 1 <= a.limit <= 200:
        ap.error("--limit must be 1 to 200")
    numbers = a.pr or [p["number"] for p in gh_json(
        ["pr", "list", "--repo", a.repo, "--state", "merged", "--limit", str(a.limit), "--json", "number"])
        if isinstance(p, dict) and isinstance(p.get("number"), int)]
    rows = []
    for n in numbers:
        pr = gh_json(["pr", "view", str(n), "--repo", a.repo, "--json", FIELDS])
        if pr.get("mergedAt"):
            rows.append(measure(pr))
    summary = {k: median(rows, k) for k in ("open_to_review_min", "ci_min", "open_to_merge_min", "fix_rounds")}
    if a.json:
        print(json.dumps({"repo": a.repo, "prs": rows, "median": summary}, indent=2))
        return
    print("%-6s %12s %8s %12s %10s %8s  %s" % ("pr", "open->review", "ci", "open->merge", "fix rounds", "commits", "title"))
    for r in rows:
        print("%-6s %12s %8s %12s %10s %8s  %s" % (
            "#%s" % r["number"], fmt(r["open_to_review_min"]), fmt(r["ci_min"]), fmt(r["open_to_merge_min"]),
            r["fix_rounds"], r["commits"], r["title"][:60]))
    print("median %12s %8s %12s %10s   (minutes; %d merged pull request(s))" % (
        fmt(summary["open_to_review_min"]), fmt(summary["ci_min"]), fmt(summary["open_to_merge_min"]),
        fmt(summary["fix_rounds"]), len(rows)))


if __name__ == "__main__":
    main()
