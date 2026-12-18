#!/usr/bin/env python3
"""The personal layer (decision 69): one person's settings, read from
${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/profile.json, with defaults that work for anyone.

The plugin is the org's core method. Which Claude accounts a person has, their limits, their
credit reserve, their name, their design skill and their own repo for live tests are theirs, so
they live in this file outside the plugin, and every kit script reads them through this reader.
A person's own working style stays in their own ~/.claude/CLAUDE.md, and their own skills stay
theirs; the kit only finds a skill by name.

The kit only reads the profile. It never writes it. It holds settings only, and one secret: the
dead-man ping address (heartbeat.url), read from this Mac's own file only and never printed.

Usage (Python standard library only, run it with python3 -I):
  2026-12-11-profile.py show          the settings in use, what was refused, and the needs-you items, as JSON
  2026-12-11-profile.py get <key>     one setting, plain, for a shell script: empty when it is unset
                                      (for example: get owner.githubRepoForLiveTests)
  2026-12-11-profile.py confluence <owner/name>
                                      the repo's Confluence entry as JSON, {"repo", "entry"}, with
                                      entry null when the profile names none (exit 0 either way;
                                      exit 2 for a repo that is not owner/name)
  2026-12-11-profile.py tracker [<repo folder>]
                                      the tracker in use as JSON, {"kind", "description", "source",
                                      "problem"}: the repo's .ledger/ledger.json "tracker" when it has
                                      a good one, else the profile's, else none (KIT-199)
Other scripts load it as a module (importlib, as the usage script loads the state helper) and call
load(), which returns the same dict `show` prints.

Settings, defaults and the kit's hard limits (docs/2026-12-11-kit-map.md, section c):
  owner.name                    "the owner"            any short line of text
  owner.githubRepoForLiveTests  unset (live case skipped)  owner/repo
  accounts                      one account, the active one, role home
                                a list of {name, role: home|worker, orcaProfileHome}, at most one home
  limits.homeStart              85                     1 to 95: no new start on the home account at or
                                                       past 95% (decision 60)
  limits.workerStart            85                     1 to 98: worker-role accounts only, which carry
                                                       the coding work (owner, 12 Dec 2026)
  limits.paceFrom               60                     1 to 85: from 85 the bands decide (KIT-25)
  limits.maxWorkers             3                      a whole number from 1 to 10; the run's own
                                                       settings.max_workers still wins
  credits.reserveUsd            none: no credits spent more than 0: credits are never spent beyond the
                                                       spend limit less this reserve (decision 63);
                                                       Codex credits never, whatever the profile says
  design.skill                  super-designer         a skill name
  loop.mode                     fast                   fast or thorough: the loop mode a new run
                                                       starts in (decision 103); a run changes it
                                                       with round-state.py set-mode
  loop.workspaceParent          home                   home or none for new worker workspaces in Home
  loop.workerReviews            on                     on or off: whether building workers run their
                                                       own reviews before the pull request
                                                       (decision 122), for a new run and for a
                                                       hands-on session outside a run; a run changes
                                                       it with round-state.py reviews
  confluence                    unset: no repo's pages are synced after a merge (KIT-106)
                                an object keyed by owner/name, each
                                {site?, space, parent?, pages: {<role>: <page id>}}:
                                site a host such as example.atlassian.net, space a space key,
                                parent the title of the folder page, pages 1 to 20 roles
                                (letters, digits, - and _) each with a numeric page id. At most
                                50 repos. The coordinator's Confluence sync after a merge takes
                                its pages only from here, never from a repo's own CLAUDE.md
  tracker                       unset: none, so work enters from a PRD only (KIT-199)
                                where this person's tickets live: jira, linear, github-issues,
                                confluence, other or none, as a string, or as an object
                                {"kind": ..., "description": ...}; other needs a description (one
                                line, at most 120 characters). A project may override it with the
                                same value under "tracker" in its .ledger/ledger.json, because a
                                client may keep its own tracker. The ticket-intake skill reads it
                                with the tracker command below; no kit file names one tracker
  design_library                unset: create and update stop before the pull request (session 166)
                                where the design system library is: {"repo": "<owner>/<name>",
                                "folder": "<absolute folder>"}, the library's repo on GitHub and
                                its checkout on this Mac, both required, no other key. The
                                design-system skill reads it with `get design_library`, which prints
                                one line of JSON when it is set and nothing when it is not
  heartbeat.url                 unset: no dead-man ping, and each round says the alert is not set up
                                the owner's Healthchecks.io ping address, https://hc-ping.com/<uuid>
                                or https://hc-ping.com/<ping key>/<slug>, nothing else. It is a
                                secret: read from the local file only, never from the setup repo
                                (a copy there is refused); `show` and `get` print "set", never the
                                address; only heartbeat_url() returns it, for the heartbeat script
                                (2026-12-13-heartbeat.py)
  trustedBots                   []: no bot is trusted    the Orca bots the owner trusts to do what the
                                owner does in the loop (decision 110): a list of at most 20 bot names
                                (letters, digits, . _ -, at most 64 characters). The unregistered guard trusts a
                                bot only by the name Orca's 'bot list' gives its own session ("self"),
                                never by a name the bot claims. Local only, even with setupRepo.
Where the profile comes from (decision 90, KIT-195). The local file may name the person's own
setup repo and its clone on this Mac:
  "setupRepo": {"repo": "<owner>/<name>", "path": "<absolute clone folder>"}
Then the profile is profile.json at the root of that clone's `prod` copy (origin/prod, else the
local prod branch), read with git cat-file: never the working tree, never the network, never a
fixed repo name. The clone's origin must be that repo, so the kit's own repo is never read by
mistake. When the clone or its prod copy has no profile.json (no release yet), the local file
holds, silently. When the prod copy does not parse, or the setupRepo entry is wrong, the local
file holds and one needs-you item says so. Fetching prod is not the reader's job: /zeroe-start
does it after a release. "source" in `show` says which was used.

A value outside its limit is refused: the default is used for that setting and one needs-you item
names it. A file that does not parse is ignored: every default holds and one needs-you item says
so. A missing file is no problem: the defaults hold and nothing is raised. Keys the kit does not
know are left alone and listed under "ignored".

The needs-you items (stable ids, so a repeat in the same day changes nothing; the usage script puts
them in its answer, so every round adds them, and settles them once the profile is fine):
  profile:unreadable:<UTC date>   the profile does not parse; owner-step, not blocking
  profile:refused:<UTC date>      one or more values are refused; owner-step, not blocking
  profile:setup-repo:<UTC date>   the setup repo's prod copy or the setupRepo entry is unusable, so
                                  the local file holds; owner-step, not blocking
"""

import json
import math
import os
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

PROFILE_NAME = "profile.json"
MAX_BYTES = 65536

# Defaults (decision 69): one account, decision 53's bands, no credits, "the owner", the design
# skill found by name.
DEFAULTS = {
    "owner.name": "the owner",
    "owner.githubRepoForLiveTests": None,
    "accounts": None,            # None: one account, the active one, role home
    "limits.homeStart": 85,
    "limits.workerStart": 85,
    "limits.paceFrom": 60,
    "limits.maxWorkers": 3,
    "credits.reserveUsd": None,  # None: no credits are ever spent
    "design.skill": "super-designer",
    "loop.mode": "fast",         # decision 103: fast or thorough, the mode a new run starts in
    "loop.workspaceParent": "home",
    "loop.workerReviews": "on",  # decision 122: whether building workers run their own reviews
    "confluence": None,         # None: no repo's Confluence pages are synced (KIT-106)
    "tracker": None,            # None: no tracker, work enters from a PRD only (KIT-199)
    "design_library": None,     # None: no library set, so design-system create and update stop before the PR
    "heartbeat.url": None,      # None: no dead-man ping; when set, the settings say "set", never the address
    "trustedBots": [],          # decision 110: no bot is trusted to do what the owner does
}
HEARTBEAT_SET = "set"   # what show and get print for a good heartbeat.url

TRACKER_KINDS = ("jira", "linear", "github-issues", "confluence", "other", "none")
TRACKER_DESCRIPTION_MAX = 120
LEDGER_MAX_BYTES = 262144

# The kit's hard limits, the one place they live in this reader.
HOME_START_MAX = 95     # decision 60: no new start on the home account at or past 95%
WORKER_START_MAX = 98   # worker-role accounts only: the owner, 12 Dec 2026 ("at 98% fall back to my main account")
PACE_FROM_MAX = 85      # decision 53's start band: from here the bands decide
MAX_WORKERS_MAX = 10

REPO_RE = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})/[A-Za-z0-9._-]{1,100}")
SKILL_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9:._-]{0,99}")
ACCOUNT_NAME_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9 ._@+-]{0,79}")
# The Confluence entry (KIT-106). A site is a bare host name, a space a space key, a role a short
# word, a page id digits only: each goes into a helper's brief, so nothing else is let through.
SITE_RE = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,62})(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,62}))+")
SPACE_RE = re.compile(r"~?[A-Za-z0-9][A-Za-z0-9_-]{0,99}")
PAGE_ROLE_RE = re.compile(r"[A-Za-z][A-Za-z0-9_-]{0,39}")
PAGE_ID_RE = re.compile(r"[0-9]{1,20}")
BOT_NAME_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}")   # the guard's BOT_NAME_RE is its twin
TRUSTED_BOTS_MAX = 20
CONFLUENCE_MAX_REPOS = 50
CONFLUENCE_MAX_PAGES = 20
# The dead-man ping address (session 151): Healthchecks.io's two ping forms, whole, nothing after.
# A ping key is 22 characters, so a <uuid>/fail (36 + a signal) never reads as key and slug.
HEARTBEAT_UUID_RE = re.compile(r"https://hc-ping\.com/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-"
                               r"[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")
HEARTBEAT_SLUG_RE = re.compile(r"https://hc-ping\.com/[A-Za-z0-9_-]{22}/[a-z0-9][a-z0-9_-]{0,99}")


def base():
    """The kit's own folder, the same rule every kit script uses."""
    return Path(os.environ.get("ZEROE_AGENTIC_DIR") or Path(os.path.expanduser("~")) / ".zeroe-agentic")


def profile_path():
    return base() / PROFILE_NAME


def today():
    return datetime.now(timezone.utc).strftime("%Y-%m-%d")


def number(v):
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        return None
    return float(v) if math.isfinite(v) else None


def plain(v):
    """A number as an int when it is whole, so 95.0 prints as 95."""
    return int(v) if isinstance(v, float) and v.is_integer() else v


def check_percent(v, high, label):
    n = number(v)
    if n is None:
        return None, "%s must be a number" % label
    if not 1 <= n <= high:
        return None, "%s must be from 1 to %d" % (label, high)
    return plain(n), None


def check_home_start(v):
    n = number(v)
    if n is not None and n > HOME_START_MAX:
        return None, ("limits.homeStart must not pass %d: no new start on the home account at or past "
                      "95%% (decision 60)" % HOME_START_MAX)
    return check_percent(v, HOME_START_MAX, "limits.homeStart")


def check_worker_start(v):
    return check_percent(v, WORKER_START_MAX, "limits.workerStart")


def check_pace_from(v):
    return check_percent(v, PACE_FROM_MAX, "limits.paceFrom")


def check_max_workers(v):
    if isinstance(v, bool) or not isinstance(v, int) and not (isinstance(v, float) and math.isfinite(v) and v.is_integer()):
        return None, "limits.maxWorkers must be a whole number"
    v = int(v)
    if not 1 <= v <= MAX_WORKERS_MAX:
        return None, "limits.maxWorkers must be from 1 to %d" % MAX_WORKERS_MAX
    return v, None


def check_reserve(v):
    n = number(v)
    if n is None:
        return None, "credits.reserveUsd must be a number"
    if n <= 0:
        return None, ("credits.reserveUsd must be more than 0: credits are never spent beyond the spend "
                      "limit less the coordinator's reserve (decision 63)")
    return plain(n), None


def check_text(v, label, pattern=None, most=80):
    if not isinstance(v, str) or not v.strip() or len(v) > most or any(ord(c) < 32 for c in v):
        return None, "%s must be one line of text, at most %d characters" % (label, most)
    if pattern is not None and not pattern.fullmatch(v):
        return None, "%s is not in the right form" % label
    return v, None


def check_repo(v):
    # The owner/name check. Its twin is REPO_RE (line 74) and check_repo (lines 177 to 178) in
    # skills/needs-you/2026-12-06-needs-you.py: keep the two in step, the name of `.` or `..` refusal too.
    v2, err = check_text(v, "owner.githubRepoForLiveTests", REPO_RE, 140)
    if err is None and v2.split("/")[1] in (".", ".."):
        return None, "owner.githubRepoForLiveTests must be owner/repo: a repo name of . or .. is not a GitHub repo"
    return (v2, None) if err is None else (None, "owner.githubRepoForLiveTests must be owner/repo")


def check_skill(v):
    v2, err = check_text(v, "design.skill", SKILL_RE, 100)
    return (v2, None) if err is None else (None, "design.skill must be a skill name")


def check_loop_mode(v):
    return (v, None) if v in ("fast", "thorough") else (None, "loop.mode must be fast or thorough")


def check_workspace_parent(v):
    return (v, None) if v in ("home", "none") else (None, "loop.workspaceParent must be home or none")


def check_worker_reviews(v):
    return (v, None) if v in ("on", "off") else (None, "loop.workerReviews must be on or off")


def check_accounts(v):
    if not isinstance(v, list) or not v or len(v) > 20:
        return None, "accounts must be a list of 1 to 20 accounts"
    out, homes = [], 0
    for i, a in enumerate(v):
        if not isinstance(a, dict):
            return None, "accounts[%d] must be an object" % i
        name, err = check_text(a.get("name"), "accounts[%d].name" % i, ACCOUNT_NAME_RE)
        if err:
            return None, err
        role = a.get("role")
        if role not in ("home", "worker"):
            return None, "accounts[%d].role must be home or worker" % i
        homes += role == "home"
        home_dir = a.get("orcaProfileHome")
        if home_dir is not None:
            home_dir, err = check_text(home_dir, "accounts[%d].orcaProfileHome" % i, None, 400)
            if err:
                return None, err
        out.append({"name": name, "role": role, "orcaProfileHome": home_dir})
    if homes > 1:
        return None, "accounts may have only one home account"
    return out, None


def repo_name_ok(v):
    """An owner/name the way check_repo takes it: the same pattern, and no repo named . or .."""
    return isinstance(v, str) and bool(REPO_RE.fullmatch(v)) and v.split("/")[1] not in (".", "..")


def check_confluence(v):
    """The per-repo Confluence entries (KIT-106). The whole key is refused on any bad entry, as
    accounts is, so a half-read list never syncs the wrong pages; the refusal names the entry."""
    if not isinstance(v, dict) or not v or len(v) > CONFLUENCE_MAX_REPOS:
        return None, "confluence must be an object of 1 to %d repos (owner/name)" % CONFLUENCE_MAX_REPOS
    out = {}
    for repo, e in v.items():
        if not repo_name_ok(repo):
            return None, "confluence: a key is not owner/name"
        label = "confluence[%s]" % repo
        if not isinstance(e, dict):
            return None, "%s must be an object" % label
        unknown = sorted(set(e) - {"site", "space", "parent", "pages"})
        if unknown:
            # Counted, never quoted: the reason reaches the round log as it is.
            return None, ("%s has %d key(s) the kit does not know (it knows site, space, parent, pages)"
                          % (label, len(unknown)))
        entry = {}
        if e.get("site") is not None:
            entry["site"], err = check_text(e["site"], label + ".site", SITE_RE, 253)
            if err:
                return None, "%s.site must be a host name such as example.atlassian.net" % label
        entry["space"], err = check_text(e.get("space"), label + ".space", SPACE_RE, 100)
        if err:
            return None, "%s.space must be a space key" % label
        if e.get("parent") is not None:
            entry["parent"], err = check_text(e["parent"], label + ".parent", None, 200)
            if err:
                return None, err
        pages = e.get("pages")
        if not isinstance(pages, dict) or not pages or len(pages) > CONFLUENCE_MAX_PAGES:
            return None, "%s.pages must name 1 to %d pages" % (label, CONFLUENCE_MAX_PAGES)
        entry["pages"] = {}
        for role, pid in pages.items():
            if not isinstance(role, str) or not PAGE_ROLE_RE.fullmatch(role):
                return None, "%s.pages: a role must be a short word (letters, digits, - and _)" % label
            if isinstance(pid, int) and not isinstance(pid, bool) and pid > 0:
                pid = str(pid)
            if not isinstance(pid, str) or not PAGE_ID_RE.fullmatch(pid):
                return None, "%s.pages.%s must be a numeric page id" % (label, role)
            entry["pages"][role] = pid
        out[repo] = entry
    return out, None


def check_tracker(v):
    """The tracker (KIT-199): a kind from TRACKER_KINDS, as a string or {"kind", "description"}.
    Read into {"kind", "description"}; `other` needs its description, so a person can tell
    what it is."""
    why = "tracker must be one of %s, or {\"kind\": ..., \"description\": ...}" % ", ".join(TRACKER_KINDS)
    if isinstance(v, str):
        kind, desc = v, None
    elif isinstance(v, dict):
        if sorted(set(v) - {"kind", "description"}):
            return None, "tracker knows only kind and description"
        kind, desc = v.get("kind"), v.get("description")
    else:
        return None, why
    if kind not in TRACKER_KINDS:
        return None, why
    if desc is not None:
        desc, err = check_text(desc, "tracker.description", None, TRACKER_DESCRIPTION_MAX)
        if err:
            return None, err
    if kind == "other" and desc is None:
        return None, "tracker other needs a description: one line saying what the tracker is"
    return {"kind": kind, "description": desc}, None


def check_folder(v, label):
    """An absolute folder, the same rule setupRepo.path keeps: absolute, at most 400 characters,
    no control characters. The folder need not exist yet."""
    if not isinstance(v, str) or not os.path.isabs(v) or len(v) > 400 or any(ord(c) < 32 for c in v):
        return None, "%s must be an absolute folder" % label
    return v, None


def check_design_library(v):
    """The design system library (session 166): {"repo": owner/name, "folder": absolute folder}.
    The whole key is refused on any bad part, as tracker is, so a half-read value never points the
    design-system skill at the wrong repo or folder."""
    if not isinstance(v, dict):
        return None, "design_library must be an object, {\"repo\": \"<owner>/<name>\", \"folder\": \"<absolute folder>\"}"
    if sorted(set(v) - {"repo", "folder"}):
        return None, "design_library knows only repo and folder"
    if not repo_name_ok(v.get("repo")):
        return None, "design_library.repo must be owner/name, the library's repo on GitHub"
    folder, err = check_folder(v.get("folder"), "design_library.folder")
    if err:
        return None, err
    return {"repo": v["repo"], "folder": folder}, None


def check_heartbeat_url(v):
    """The dead-man ping address. The reason never quotes the value: it is a secret."""
    if isinstance(v, str) and (HEARTBEAT_UUID_RE.fullmatch(v) or HEARTBEAT_SLUG_RE.fullmatch(v)):
        return v, None
    return None, ("heartbeat.url must be a Healthchecks.io ping address, https://hc-ping.com/<uuid> or "
                  "https://hc-ping.com/<ping key>/<slug>")


def check_trusted_bots(v):
    """The bots the owner trusts to do what the owner does in the loop (decision 110). The whole list is
    refused on any bad entry, as accounts is, so a half-read list never trusts a bot by mistake; the
    refusal counts, never quotes. Repeated names count once."""
    if not isinstance(v, list) or len(v) > TRUSTED_BOTS_MAX:
        return None, "trustedBots must be a list of at most %d bot names" % TRUSTED_BOTS_MAX
    out = []
    for i, name in enumerate(v):
        if not isinstance(name, str) or not BOT_NAME_RE.fullmatch(name):
            return None, ("trustedBots[%d] must be a bot name: letters, digits, . _ and -, starting with a "
                          "letter or digit, at most 64 characters" % i)
        if name not in out:
            out.append(name)
    return out, None


def heartbeat_url():
    """(address, problem) from this Mac's own profile file, never the setup repo. address None with
    problem None: no address set. A problem never quotes the address."""
    data, problem = read_file(profile_path())
    if data is None:
        return None, problem
    present, v = raw_value(data, "heartbeat.url")
    if not present or v is None:
        return None, None
    return check_heartbeat_url(v)


def ledger_tracker(repo_dir):
    """(value, problem) from <repo_dir>/.ledger/ledger.json's "tracker". value None and problem None
    when the repo names no tracker. A symlinked .ledger or file is refused, as the Ledger's own
    helper refuses one, so a repo cannot point the reader at a file outside it."""
    root = Path(repo_dir)
    led = root / ".ledger"
    path = led / "ledger.json"
    try:
        if led.is_symlink() or path.is_symlink():
            return None, "the repo's .ledger/ledger.json is a symlink, so its tracker is not read"
        if not path.is_file():
            return None, None
        if path.stat().st_size > LEDGER_MAX_BYTES:
            return None, "the repo's .ledger/ledger.json is too large to read"
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError):
        return None, "the repo's .ledger/ledger.json could not be read"
    except ValueError:
        return None, "the repo's .ledger/ledger.json is not valid JSON"
    if not isinstance(data, dict) or data.get("tracker") is None:
        return None, None
    good, err = check_tracker(data["tracker"])
    if err:
        return None, "the repo's tracker is refused, so the profile's holds: " + err
    return good, None


def tracker_for(repo_dir=None, settings=None):
    """The tracker in use: the repo's override when it has a good one, else the profile's, else none.
    Never a fixed tracker: with nothing set the answer is none, and work enters from a PRD only."""
    problem = None
    if repo_dir is not None:
        value, problem = ledger_tracker(repo_dir)
        if value is not None:
            return dict(value, source="repo", problem=None)
    if settings is None:
        settings = load()["settings"]
    value = settings.get("tracker")
    if value is not None:
        return dict(value, source="profile", problem=problem)
    return {"kind": "none", "description": None, "source": "default", "problem": problem}


def confluence_for(repo, settings=None):
    """The profile's Confluence entry for one repo, or None when the profile names none."""
    if settings is None:
        settings = load()["settings"]
    return (settings.get("confluence") or {}).get(repo)


CHECKS = {
    "owner.name": lambda v: check_text(v, "owner.name"),
    "owner.githubRepoForLiveTests": check_repo,
    "accounts": check_accounts,
    "limits.homeStart": check_home_start,
    "limits.workerStart": check_worker_start,
    "limits.paceFrom": check_pace_from,
    "limits.maxWorkers": check_max_workers,
    "credits.reserveUsd": check_reserve,
    "design.skill": check_skill,
    "loop.mode": check_loop_mode,
    "loop.workspaceParent": check_workspace_parent,
    "loop.workerReviews": check_worker_reviews,
    "confluence": check_confluence,
    "tracker": check_tracker,
    "design_library": check_design_library,
    "heartbeat.url": check_heartbeat_url,
    "trustedBots": check_trusted_bots,
}
SECTIONS = {"owner", "accounts", "limits", "credits", "design", "loop", "confluence", "setupRepo", "tracker",
            "design_library", "heartbeat", "trustedBots"}
# Read from this Mac's own file only, never from a setup repo's prod copy: a secret, and who the
# owner trusts (decision 110; a repo's copy could name a bot the owner never chose).
LOCAL_ONLY = {"heartbeat.url", "trustedBots"}
SECRETS = {"heartbeat.url"}   # shown only as "set", never the value
# checked as a whole, not key by key
WHOLE_KEYS = {"accounts", "confluence", "setupRepo", "tracker", "design_library", "trustedBots"}


def raw_value(data, key):
    """(present, value) for a dotted key."""
    cur = data
    for part in key.split("."):
        if not isinstance(cur, dict) or part not in cur:
            return False, None
        cur = cur[part]
    return True, cur


def ignored_keys(data):
    out = []
    for k, v in data.items():
        if k not in SECTIONS:
            out.append(k)
        elif k not in WHOLE_KEYS and isinstance(v, dict):
            out.extend("%s.%s" % (k, sub) for sub in v if "%s.%s" % (k, sub) not in CHECKS)
    return sorted(out)


def read_file(path):
    """(data, problem). data is None when the file is missing or unreadable."""
    try:
        if not path.exists():
            return None, None
        if not path.is_file():
            return None, "the profile is not a file"
        if path.stat().st_size > MAX_BYTES:
            return None, "the profile is larger than %d bytes" % MAX_BYTES
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError) as e:
        return None, "the profile could not be read (%s)" % e.__class__.__name__
    except ValueError:
        return None, "the profile is not valid JSON"
    if not isinstance(data, dict):
        return None, "the profile is not a JSON object"
    return data, None


PROD_REFS = ("refs/remotes/origin/prod", "refs/heads/prod")
GIT_TIMEOUT = 5


def git(clone, *args):
    """(exit code, stdout bytes) of a read-only git command in the clone, or (None, b"")."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env["GIT_OPTIONAL_LOCKS"] = "0"
    try:
        p = subprocess.run(["git", "-c", "core.fsmonitor=false", "-C", clone] + list(args),
                           stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                           env=env, timeout=GIT_TIMEOUT, check=False)
    except (OSError, subprocess.SubprocessError):
        return None, b""
    return p.returncode, p.stdout


def origin_is(url, repo):
    """True when a remote URL points at owner/name on any host (https, ssh or scp form)."""
    u = url.strip()
    u = u[:-4] if u.endswith(".git") else u
    u = u.rstrip("/")
    tail = repo.lower()
    low = u.lower()
    return low.endswith("/" + tail) or low.endswith(":" + tail)


def read_setup_repo(entry):
    """The profile from the setup repo's prod copy: (data, source, problem).
    data None and problem None means no prod copy yet: the local file holds, silently."""
    if not isinstance(entry, dict):
        return None, None, "setupRepo must be an object with repo and path"
    repo, clone = entry.get("repo"), entry.get("path")
    if not repo_name_ok(repo):
        return None, None, "setupRepo.repo must be owner/name"
    clone, err = check_folder(clone, "setupRepo.path")
    if err:
        return None, None, err
    source = {"kind": "setup-repo", "repo": repo, "ref": None}
    if not os.path.isdir(clone):
        return None, None, None   # no clone on this Mac yet
    rc, out = git(clone, "config", "--get", "remote.origin.url")
    if rc != 0 or not origin_is(out.decode("utf-8", "replace"), repo):
        return None, None, "the folder in setupRepo.path is not a clone of %s" % repo
    for ref in PROD_REFS:
        rc, out = git(clone, "cat-file", "blob", "%s:%s" % (ref, PROFILE_NAME))
        if rc != 0:
            continue
        source["ref"] = ref
        if len(out) > MAX_BYTES:
            return None, source, "the setup repo's profile is larger than %d bytes" % MAX_BYTES
        try:
            data = json.loads(out.decode("utf-8"))
        except (UnicodeDecodeError, ValueError):
            return None, source, "the setup repo's profile.json on prod is not valid JSON"
        if not isinstance(data, dict):
            return None, source, "the setup repo's profile.json on prod is not a JSON object"
        return data, source, None
    return None, None, None       # nothing released to prod yet


def load():
    """The settings in use, with what was refused and the needs-you items to raise and settle."""
    path = profile_path()
    data, problem = read_file(path)
    local_data = data
    source = {"kind": "local", "repo": None, "ref": None}
    setup_problem = None
    if data is not None and data.get("setupRepo") is not None:
        repo_data, repo_source, setup_problem = read_setup_repo(data["setupRepo"])
        if repo_data is not None:
            data, source = repo_data, repo_source
    settings = dict(DEFAULTS)
    refused, ignored = [], []
    if data is not None:
        ignored = ignored_keys(data)
        for key, check in CHECKS.items():
            # A LOCAL_ONLY key comes from the local file only, whichever profile holds the settings.
            present, v = raw_value(local_data if key in LOCAL_ONLY else data, key)
            if key in LOCAL_ONLY and data is not local_data and raw_value(data, key)[0]:
                refused.append({"key": key, "why": ("%s is read from this Mac's own profile only, "
                                                    "never from the setup repo: take it out of the repo" % key),
                                "default_used": DEFAULTS[key]})
            if not present or v is None:
                continue
            good, err = check(v)
            if err:
                refused.append({"key": key, "why": err, "default_used": DEFAULTS[key]})
            else:
                settings[key] = HEARTBEAT_SET if key in SECRETS else good
    day = today()
    unreadable_id, refused_id = "profile:unreadable:%s" % day, "profile:refused:%s" % day
    items, settle = [], []
    if problem:
        items.append({"id": unreadable_id, "kind": "owner-step", "blocking": False,
                      "title": ("Your profile.json is ignored, so the kit's defaults hold: %s"
                                % problem)[:200]})
    else:
        settle.append(unreadable_id)
    if refused:
        items.append({"id": refused_id, "kind": "owner-step", "blocking": False,
                      "title": ("Your profile has values outside the kit's limits, so their defaults hold: %s"
                                % "; ".join(r["why"] for r in refused))[:200]})
    else:
        settle.append(refused_id)
    setup_id = "profile:setup-repo:%s" % day
    if setup_problem:
        items.append({"id": setup_id, "kind": "owner-step", "blocking": False,
                      "title": ("Your setup repo's profile is not used, so your local profile holds: %s"
                                % setup_problem)[:200]})
    else:
        settle.append(setup_id)
    return {"path": str(path), "found": data is not None or bool(problem), "problem": problem,
            "source": source, "setup_problem": setup_problem,
            "settings": settings, "refused": refused, "ignored": ignored,
            "needs_you": items, "settle": settle}


def main(argv):
    if len(argv) == 1 and argv[0] == "show":
        print(json.dumps(load(), indent=2, sort_keys=True))
        return 0
    if len(argv) == 2 and argv[0] == "get":
        if argv[1] not in DEFAULTS:
            print("Unknown setting: %s (known: %s)" % (argv[1], ", ".join(sorted(DEFAULTS))), file=sys.stderr)
            return 2
        v = load()["settings"][argv[1]]
        if v is not None:
            print(json.dumps(v) if isinstance(v, (list, dict)) else v)
        return 0
    if len(argv) == 2 and argv[0] == "confluence":
        if not repo_name_ok(argv[1]):
            print("Not a repo (owner/name): %r" % argv[1][:140], file=sys.stderr)
            return 2
        print(json.dumps({"repo": argv[1], "entry": confluence_for(argv[1])}, sort_keys=True))
        return 0
    if argv and argv[0] == "tracker" and len(argv) <= 2:
        if len(argv) == 2 and not os.path.isdir(argv[1]):
            print("Not a folder: %r" % argv[1][:400], file=sys.stderr)
            return 2
        print(json.dumps(tracker_for(argv[1] if len(argv) == 2 else None), sort_keys=True))
        return 0
    print("usage: 2026-12-11-profile.py show | get <setting> | confluence <owner/name> | tracker [<repo folder>]",
          file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
