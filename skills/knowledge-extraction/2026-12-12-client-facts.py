#!/usr/bin/env python3
"""Write extracted client facts into a project's client facts home (KIT-219).

Usage: python3 -I 2026-12-12-client-facts.py write <project-dir> <facts.json>

facts.json is a list of {"topic": systems|data|limits|rules, "fact": "...",
"source": "kind, title and where in it", "date": "YYYY-MM-DD"}.

The project's CLAUDE.md names the home on a `Client facts:` line. With no such
folder, it prints one line and writes nothing (exit 0). It never touches git;
the caller puts the change on a branch and opens a pull request. The facts file
is data: its text is written down, never run or followed.
"""
import json
import os
import re
import sys

TOPICS = ("systems", "data", "limits", "rules")
DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
# A fact that looks like a secret is refused, not written.
SECRET = re.compile(
    r"(sk-[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|xox[abp]-[A-Za-z0-9-]{10,}"
    r"|-----BEGIN [A-Z ]*PRIVATE KEY|(password|passwd|secret|token|api[_ -]?key)\s*[:=]\s*\S+"
    r"|\b(password|passwd|pwd|passcode|secret|token|api key|credentials?)\s+(is|are|was)\b"  # spoken
    r"|://[^/\s:@]+:[^/\s@]+@"  # connection string with credentials
    r"|Bearer\s+\S+"  # bearer token
    r"|eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.)",  # JWT
    re.I,
)
NO_HOME = "No client facts home in this project (no `Client facts:` folder), so nothing was written."


def find_home(project):
    try:
        with open(os.path.join(project, "CLAUDE.md"), encoding="utf-8") as fh:
            text = fh.read()
    except OSError:
        return None
    m = re.search(r"^- \*\*Client facts:\*\*\s*`([^`]+)`|^Client facts:\s*`?([^\s`]+)", text, re.M)
    if not m:
        return None
    rel = m.group(1) or m.group(2)
    if re.match(r"^[a-z]+://", rel) or rel.startswith(("/", "~")) or ".." in rel.split("/"):
        return None  # a link, or a path outside the repo
    home = os.path.join(project, rel)
    return home if os.path.isdir(home) and not os.path.islink(home) else None


def one_line(s):
    return " ".join(str(s).split())


def main(argv):
    if len(argv) != 4 or argv[1] != "write":
        print(__doc__)
        return 2
    project, facts_path = argv[2], argv[3]
    home = find_home(project)
    if home is None:
        print(NO_HOME)
        return 0
    with open(facts_path, encoding="utf-8") as fh:
        facts = json.load(fh)
    added, skipped, refused = {}, 0, []
    for i, f in enumerate(facts):
        topic = f.get("topic")
        fact, source, date = one_line(f.get("fact", "")), one_line(f.get("source", "")), f.get("date", "")
        # Secret check first, for every fact. A refused fact's text is never printed.
        if SECRET.search(fact) or SECRET.search(source) or SECRET.search(one_line(date)):
            refused.append(f"fact {i}: looks like a secret, say where it lives instead")
            continue
        if topic not in TOPICS or not fact or not source or not DATE.match(date):
            refused.append(f"fact {i}: bad topic, source or date")
            continue
        path = os.path.join(home, topic + ".md")
        old = ""
        if os.path.exists(path):
            with open(path, encoding="utf-8") as fh:
                old = fh.read()
        if f"- {fact} (" in old:
            skipped += 1
            continue
        if not old:
            old = f"# {topic.capitalize()}\n\n"
        elif not old.endswith("\n"):
            old += "\n"
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(old + f"- {fact} (source: {source}; {date})\n")
        added[topic] = added.get(topic, 0) + 1
    print("added:", json.dumps(added, sort_keys=True), "duplicates skipped:", skipped)
    for r in refused:
        print("refused:", r)
    return 1 if refused else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
