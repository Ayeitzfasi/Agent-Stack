"""Maintain one same-repository main -> prod proposal. Only a person releases.

Called by round-state release-pr. GitHub REST contracts:
https://docs.github.com/en/rest/pulls/pulls (list, create, update body)
https://docs.github.com/en/rest/commits/commits#compare-two-commits
"""
import html
import re

START = "<!-- zeroe release start -->"
END = "<!-- zeroe release end -->"


def description(pages, checks, previous):
    # Compare includes side branches. Follow main's first parents so a merged
    # feature gets one line, without all its intermediate commits.
    commits = {c["sha"]: c for page in pages for c in page["commits"]}
    sha = checks["sha"]
    if len(commits) != pages[0]["ahead_by"] or sha not in commits:
        raise ValueError("Incomplete comparison against prod")
    changes = []
    while sha in commits:
        c = commits.pop(sha)
        lines = c["commit"]["message"].strip().splitlines()
        title = lines[0]
        if title.startswith("Merge pull request #") and len(lines) > 2:
            title = lines[2]
        title = re.sub(r"^Merge session \d+: [^,]+, ", "", title)
        changes.append("- " + html.escape(title).replace("@", "@\u200b"))
        sha = c["parents"][0]["sha"]
    body = "\n".join([
        START, "## What goes live", *reversed(changes), "",
        "## How it was tested",
        f"[GitHub checks on main]({checks['url']}) passed for `{checks['sha'][:12]}`. "
        "Before merging, check that this pull request still shows that commit and its checks pass. "
        "Follow the project's release checklist.", "",
        "## How to undo it",
        "The person releasing can redeploy the last working version or revert this release "
        "with the project's rollback runbook. Bring main back in line before releasing again.",
        "", "Only a person may merge this pull request. Leave auto-merge off.", END])
    # Keep hand-written notes and checklist ticks outside our section.
    if START not in previous and END not in previous:
        return (body + "\n\n" + previous).rstrip()
    if previous.count(START) != 1 or previous.count(END) != 1 or previous.index(END) < previous.index(START):
        raise ValueError("Check the release markers before replacing notes")
    return previous.split(START)[0] + body + previous.split(END)[1]


def prepare(repo, checks, gh_json):
    """Return the release PR number, or None for a quiet skip."""
    def api(path, *args):
        rc, data, error = gh_json(["api", "--hostname", "github.com", f"repos/{repo}/{path}", *args])
        if rc:
            raise ValueError(error)
        return data

    def prod_head():
        refs = api("git/matching-refs/heads/prod")
        return next((r["object"]["sha"] for r in refs if r["ref"] == "refs/heads/prod"), None)

    def validate(pr):
        if (pr["state"] != "open" or type(pr["number"]) is not int or pr["number"] <= 0
                or pr["head"]["ref"] != "main" or pr["base"]["ref"] != "prod"
                or pr["head"]["sha"] != checks["sha"] or pr["base"]["sha"] != prod
                or any(pr[side]["repo"]["full_name"].lower() != repo.lower() for side in ("head", "base"))
                or pr.get("auto_merge") is not None):
            raise ValueError("Check release branches, head and auto-merge before proceeding")
        return pr

    def lookup():
        prs = api(f"pulls?state=open&base=prod&head={repo.split('/')[0]}:main")
        if len(prs) > 1:
            raise ValueError("Multiple release pull requests found")
        return validate(prs[0]) if prs else None

    prod = prod_head()
    if prod is None or prod == checks["sha"]:
        return None
    if not re.fullmatch("[0-9a-f]{40}", prod):
        raise ValueError("Invalid prod revision")
    pages = api(f"compare/{prod}...{checks['sha']}?per_page=100", "--paginate", "--slurp")
    if pages[0]["ahead_by"] == 0 or not pages[0]["files"]:
        return None
    existing = lookup()
    previous = (existing or {}).get("body") or ""
    body = description(pages, checks, previous)
    if prod_head() != prod or api("git/ref/heads/main")["object"]["sha"] != checks["sha"]:
        raise ValueError("Branches moved during release preparation")
    if not existing:
        try:
            created = api("pulls", "-X", "POST", "-f", "base=prod", "-f", "head=main",
                          "-f", "title=Release checked changes from main", "-f", "body=" + body)
        except ValueError:
            # GitHub may have accepted a timed-out create, or another caller won.
            # Never issue a second POST in this operation.
            existing = lookup()
            if not existing:
                raise
            previous = existing.get("body") or ""
            body = description(pages, checks, previous)
        else:
            return validate(created)["number"]
    if body != previous:
        validate(api(f"pulls/{existing['number']}", "-X", "PATCH", "-f", "body=" + body))
    return existing["number"]
