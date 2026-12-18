#!/usr/bin/env python3
"""Usage check for the loop: decision 53's bands, read before every start and on every round.

Run it with python3 -I. Python 3 standard library only, and no model call, so the precheck can
run it. It reads `orca account list --json` (the `orca` on PATH, as the state helper runs it),
or the file given with --from, for tests. It only reads: it changes no state and starts nothing,
except start-terminal and read-screen below, which open an Orca terminal on one account.

Decision 53 is the one home of the bands and their exceptions; this script builds them as written
there. In this part (part 1 of the plan task "Check usage before every start, by decision 53's
bands") it reads one Claude account: `result.rateLimits.claude`, and `result.rateLimits.codex`.
For each plan it takes the session and weekly `usedPercent` and `resetsAt`, and `extraUsage`.
A plan's figure is the higher of its session and weekly figures, and its band comes from that.

Commands. Each prints JSON on stdout; when it refuses, it also prints a one-line reason on stderr.
  read [--run RUN] [--from FILE]
        both plans' figures and bands, the soonest resetsAt, the extra-usage state and whether the
        Codex control is proved, and `next_check`: one minute after the soonest future reset of a
        plan window holding work back, when the next round should run (null when none holds).
        Exit 0; exit 3 when neither plan can be read.
  decide-start --kind worker|review [--files LIST] [--run RUN] [--from FILE] [--running N]
               [--max-workers N]
        one action for a new start: start-claude, start-codex or hold, with the reason. A worker
        that would start on Claude is held by the pace cap too (`pace: <n> running, cap <m> at
        <x>%`), with the running count and max_workers from the run's state. When --run is given
        and its state cannot be read, a worker is held (`pace: <why>`): the cap fails closed.
        --running and --max-workers are for tests only and override the state.
        Exit 0 for a start, 4 for hold, 3 when the read failed (hold too: nothing starts).
  decide-running [--agent claude|codex] [--files LIST] [--run RUN] [--from FILE]
        one action for a running worker (a Claude worker unless --agent codex): go-on,
        wait-in-place, hand-over-codex (with a resume note), or worker-stop (with a resume note,
        and a restart with --retry-of after the restart_after time it prints). Exit 0; exit 3 when
        the read failed (then go-on: nothing can be decided without a reading, and the round
        raises the needs-you item). With --account NAME and more than one account in the profile,
        it decides for the worker's own account: go-on below that account's limit, else `move`
        (to another account with room, with `to`), else worker-stop or the bands as before.
  pick --kind worker|review|coordinator [--agent claude|codex] [--files LIST] [--workspace WS] [--run RUN] [--from FILE]
       [--screens DIR] [--now ISO] [--running N] [--max-workers N]
        which account a new start goes on (decisions 58, 60 and 77). The eligible Codex account
        competes with the selected Claude account on used plan percentage; Claude wins a tie.
        For workers --agent limits the choice to that tool. Claude coordinators need five points below the account limit.
        With several Claude accounts, a worker account
        (its saved /usage screen) goes
        first while its figure is below its limit (limits.workerStart, up to 98) with room for
        the start's expected use; the home account (Orca's reading, limits.homeStart, at most 95)
        is the backup. An account fails as a candidate when its profile home is unusable, its
        kit is not the main account's, or it has not trusted the workspace: the workspace, a
        folder above it, or its repo's main checkout or a folder above that, where Claude Code
        records a worktree's trust (KIT-252; git finds the main checkout of an existing
        workspace, and the run's recorded repo_path stands in for one not made yet, which must sit
        directly in a workspaces folder: one that holds a worktree `git worktree list` shows or the
        run's state records, KIT-302). Prints `action`
        (start-claude, start-codex, hold or read-first), `provider`, `account`, `model`, `accounts`, `items` and
        `line`. Exit 0 start, 4 hold, 5 read-first (a worker account's screen is missing or over
        30 minutes old: read-screen it, then pick again), 3 the read failed.
  start-terminal [--account NAME] --workspace WS --title T [--files LIST] [--fix-round N]
                 [--raise-why TEXT] [--effort medium|high] [--model M] [--fresh-shell HANDLE]
                 [--agent claude|codex] [--coordinator --bind RUN --note PATH]
        opens the worker's terminal: `orca terminal create` running
        `env -- CLAUDE_CONFIG_DIR='<the account's profile home>' claude --model M --effort E
        --autocompact 300k --strict-mcp-config --dangerously-skip-permissions` (no CLAUDE_CONFIG_DIR for an account with no
        profile home; `env --` keeps Orca from putting its --plugin-dir ahead of the flags,
        which Claude Code 2.1.347 refuses in a folder not yet trusted: see account_terminal).
        --account may be left out when the profile has one account. E is
        decision 56's: medium, or high for a rules task (rules_hits on --files), fix round 3
        (fix rounds 1 and 2 both blocked), or a --raise-why reason (security-sensitive code); `--effort high` alone is
        refused. Prints Orca's answer with the terminal's handle, and the effort's one line,
        `effort <E> for <title>: <why>`, on stderr for the round log. Never `orca account select`.
        The terminal's title is T cleaned (terminal_title): each run of characters outside
        letters, digits, space and ._:#()- becomes one space, cut to 80. Only a T with nothing
        left, or over 1000 characters, is refused. start-effort cleans --title the same way.
        With --coordinator it opens nothing (KIT-225): it prints, on one line, the coordinator's
        handover command for the coordinator to type out in full, so the guard reads it whole:
        `orca terminal create --worktree "path:WS" --title coordinator --json --command "orca
        orchestration run-use --id RUN && CLAUDE_CONFIG_DIR='<profile home>' claude --model M
        --effort high --autocompact 500k --dangerously-skip-permissions --settings <kit
        folder>/coordinator-settings.json '<first prompt naming RUN and PATH>'"`, with no
        --strict-mcp-config and no effort line. T must be `coordinator`. --effort medium, --files,
        --fix-round and --raise-why are refused with it, and --bind and --note without it.
        For Codex workers use Orca worker-start --worktree "path:WS" --agent codex.
        With --coordinator --agent codex, the same bind and prompt surround a Codex start with
        the model and effort from the codex_coordinator role. Omit --account for Codex.
  start-effort [--files LIST] [--fix-round N] [--raise-why TEXT] [--title T]
        the same effort decision with no terminal, for planning a Claude retry:
        prints JSON with `effort`, `model`, `reason` and `line`.
  read-screen --account NAME --workspace WS [--screens DIR]
        reads the account's /usage screen in a short Claude Code session on it (no model call),
        closes the terminal, and saves the screen to <screens>/<NAME>.txt when it parses.
        Exit 0 saved, 1 not.
  account-home NAME
        prints the account's profile home (empty for the home account without one). Exit 2 for
        an unknown account, 1 when its folder cannot be used.
  codex-refused <workspace>
        the hand-off's symlink check for a Codex worker's change: refuses a symlink anywhere in the
        change, and no path for what it is (decision 113). Reads git status with every untracked
        and ignored file, with fsmonitor and hooks off. Prints each symlinked path, one per line.
        Exit 0 none, 1 when there is one, 3 when git cannot read the workspace.
  codex-secrets <workspace>
        the hand-off's secret scan: each added line of the change (new files too), against
        CODEX_SECRET_SHAPES. Prints "<file>: <what it looks like>", never the line. Exit 0 none,
        1 on a hit, 3 when git cannot read the workspace. It stages into a throwaway index only.
  codex-report <file>
        a Codex worker's final message, read as data: exactly the doc's "CODEX WORKER DONE" or
        "CODEX WORKER BLOCKED" form, at most REPORT_MAX bytes, no control characters and no
        secret shape. Prints its parts as JSON. Exit 0 DONE, 4 BLOCKED, 1 anything else.
  codex-paths
        JSON: `home`, the inherited Orca account home (null if invalid), otherwise the workers'
        Codex home (decision 66, <state folder>/CODEX_WORKERS_HOME),
        and `binary`, the newest Orca Codex runtime's bin/codex under CODEX_RUNTIMES (null when
        missing or unsafe, with a reason on stderr). It makes nothing and runs nothing.
LIST is the task's file list, comma-separated, as its queue file's `files:` line gives it.

Stale readings (KIT-25): a Claude window whose reading was taken (`updatedAt`, the window's or else the
plan's) before its `resetsAt`, read after that time, has reset: it counts as 0%, and the line says
"stale reading past reset". A Codex reading past its reset, over 30 minutes old or from the future
keeps its reported percentage and cannot take a start. Without `updatedAt` a window is read as it is.

The pace cap (KIT-25): below the pace threshold (the profile's `limits.paceFrom`, default 60) in
Claude's 5-hour window (`session`), at most max_workers workers run at once; from it, one fewer
(never below 1); from START_LIMIT the bands decide,
as before. Claude's pace reduction does not apply to reviews or Codex. The worker picker still
respects the run's maximum number of workers.

Every answer carries `needs_you`, the items the round adds with needs-you's `add` (stable ids,
so a repeat changes nothing), and `settle`, the ids it closes with `done`:
  - a failed or empty read: one `failure` item, `usage:read-failed:<UTC date>`;
  - Claude at 100% with work going on credits, or Claude's extra usage that cannot be read: one
    `owner-step` item, not blocking, `usage:claude-extra-usage:<UTC date>`;
  - Claude at 100% with its credits within the coordinator's reserve: one `owner-step` item,
    blocking, `usage:claude-credits-reserve:<UTC date>`;
  - Codex at 100%: one `owner-step` item, not blocking, `usage:codex-limit:<UTC date>`, saying
    the owner may use their free usage reset. The loop never resets anything itself.
The date in the id raises each again once a day while it lasts, and never twice in one day.

Credits (decision 63, which revises decision 53 part 1):
  - Claude: the loop may spend extra usage up to the spend limit, keeping the person's credit
    reserve (USD, the profile's `credits.reserveUsd`, below) under it for the coordinator. Credits
    are usable while `extraUsage` is on and `spent` is more than the reserve below `spendLimit`;
    Claude then has room for starts at any figure, and a running worker at 100% goes on. Within
    the reserve, or when the setting cannot be read, nothing new starts at 100% and a running
    worker there gets worker-stop with a resume note (waiting would spend credits). A limit at or
    below what is spent is no credits, as before. With no reserve in the profile (the default),
    no credits are ever spent: the same as within the reserve, but at 100% with room the item is
    a non-blocking one saying no reserve is set (session 10, new-oq-13).
  - Codex: never credits. Its extra usage cannot be read (`extraUsage` is null), so it counts as
    "could spend": no new Codex start (nor a hand-over) from CODEX_START_LIMIT, and a running
    Codex worker at 100% gets worker-stop with a resume note and never waits in place.
  - The account this script reads is `rateLimits.claude`, the active one, which is the home
    account (decision 58 part 3: the loop never runs `orca account select`). A worker account
    with a spend limit of 0 reads as no credits, so its worker waits in place, as before.

The coordinator's decisions for this part (decision 32, 8 Dec 2026):
  - The Codex control counts as proved only when <state folder>/codex-control.json is a file
    with "proved": true and the selected Orca binary and version. Part 2 writes it. The state folder is the run's folder,
    ${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/coordinator/<run id>/. Missing, unreadable, or no
    --run: not proved, so the legacy sandbox route is refused. The supervised Orca picker uses
    the selected local account. The coordinator verifies the managed rollout before dispatch.
  - Rules files (RULES_* below): a task with any of them in its file list is a rules task, which
    starts at high effort (decision 56) and goes to Codex like any other task under the same
    bands (decision 113, revising decision 53 part 4). CLAUDE.md and AGENTS.md count in any
    folder. A folder entry counts when it holds a rules path (`skills/` holds `skills/coordinate/`; the top folder holds them all).
    A path that is absolute, starts with ~ or has a `..` part, and an empty list, count as rules
    tasks too: what cannot be read fails closed.
  - Extra usage could be spent when `extraUsage.enabled` is true and `spent` is below
    `spendLimit`, or when the setting cannot be read (null, missing, or numbers missing).
    Enabled with `spendLimit` at or below `spent` (0 and 0, say) is blocked, like off. Whether
    the spent amount resets each month is not known, so any room counts.
  - "If Codex reaches 100% first: back to Claude, up to 100%" applies only while the Codex control
    is proved: without it Codex was never in use, so the 85% and 95% bands hold starts as
    written. With the control proved and Codex past the point where it takes new starts (its
    start limit, decision 63), workers and reviews both start on Claude up to 100%. "Pick the
    Claude account for each start" narrows this: with more than one account, decision 58 part
    (2) and decision 60 keep every new start below the home account's limit, and up to 100% only
    on a worker account.
  - With credits usable, a free plan still goes first: an app-code task past Claude's start limit
    goes to Codex while Codex can take it, and Claude on credits takes it otherwise.
  - The credits-in-use and reserve items are raised only while Claude is at 100%, when a start
    would go on credits. Below that, the bands hold starts and no credits are spent, so an item
    would only be noise. Extra usage that cannot be read is no longer blocking: under decision 63
    the owner has nothing to switch off, and the script already stops a worker at 100% and holds starts.
  - The reserve is checked against each reading, start by start, so several starts in one round,
    or workers already running on credits, may spend into it before the next reading shows it.
    The account's own spend limit still caps the total.
  - CODEX_START_LIMIT is 95, decision 53's hand-over figure: a Codex task started later would
    likely meet 100% and be stopped. Decision 63 names a Codex start limit without a figure.

Like every kit script it stands alone, so a few small helpers repeat others on purpose: the state
folder and run id rule are round-state.py's BASE and RUN_ID_RE, and the footer plugin
(plugins/2026-12-07-usage-footer/src/usage.mjs) parses the same Orca answer in JavaScript. A
change to Orca's answer is fixed in both. The state helper's parse_spec drops a folder's trailing
slash, so rules_hits also counts a bare folder name (`hooks`) that holds a rules path. The Codex
checks do not repeat the safe git options: they load round-state.py's safe_git and run the
workspace helper's repo_config_runs_nothing first, as the shell scripts do.

The core limits are named values in one place (START_LIMIT, HANDOVER_FROM, FULL,
CODEX_START_LIMIT), so "Pick the Claude account for each start" can change them and add decision
60's 95% for the home account. That task also reads `inactiveClaudeAccounts`; this one does not.

The personal layer (decision 69, plan task "Move personal settings out of the plugin"): a
person's own settings come from their profile, ${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/profile.json,
through the kit's one reader, 2026-12-11-profile.py beside this script, which holds the defaults
and refuses a value outside the kit's hard limits. This script uses:
  - `credits.reserveUsd`: the credit reserve above. Default none: no credits are spent.
  - `limits.paceFrom` (default 60) and `limits.maxWorkers` (default 3, used only when the run's
    state gives no settings.max_workers): the pace cap.
  - `limits.homeStart` and `limits.workerStart`: read, checked and shown under `profile` in every
    answer, not yet applied. This script reads one account, the active one, and decision 60's 95%
    for the home account holds only while every worker account is past 85%, which it cannot see.
    So decision 53's START_LIMIT holds for the one account read until "Pick the Claude account for
    each start" reads every account and applies them (session 10, new-oq-1).
The reader's needs-you items (a profile that does not parse, or refused values) join this
script's own, so every round raises them and settles them once the profile is fine.
"""

import argparse
import functools
import json
import math
import os
import re
import selectors
import subprocess
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

# ---------------------------------------------------------------- the bands (decision 53 part 3)
START_LIMIT = 85     # from here: no new Claude workers or reviews; new tasks go to Codex
HANDOVER_FROM = 95   # from here: running Claude workers hand over to Codex; requested reviews wait
FULL = 100           # Claude at 100%: no new tasks; a running worker waits in place (or the exception)

# ---------------------------------------------------------------- credits (decision 63)
# The Claude credit reserve is the person's own setting, the profile's credits.reserveUsd (see
# credit_reserve below); with none, no credits are spent.
CODEX_START_LIMIT = 95   # from here: no new Codex start while Codex credits could be spent (always: null)

# ---------------------------------------------------------------- the pace cap (KIT-25, 11 Dec 2026)
# The pace threshold and the default max_workers are the person's own settings, the profile's
# limits.paceFrom and limits.maxWorkers (decision 69); the profile reader holds their defaults (60
# and 3). max_workers is the run's own setting (settings.max_workers in the run's state, kept by
# 2026-12-06-round-state.py); the profile's value is used only when the state does not give one.
NEXT_CHECK_AFTER = 60      # seconds after a reset that the next round runs, so held work resumes

BANDS = (  # (from, name): a plan's figure falls in the last band whose start it has reached
    (0, "normal"),
    (START_LIMIT, "no-new-starts"),
    (HANDOVER_FROM, "handover"),
    (FULL, "full"),
)

# ---------------------------------------------------------------- the rules files
RULES_NAMES = ("claude.md", "agents.md")          # in any folder
RULES_FOLDERS = (                                  # everything under these
    "hooks/", ".claude/", ".claude-plugin/", ".github/workflows/",
    "skills/coordinate/",
)
RULES_FILES = ("bots/2026-12-06-worker-rules.md", "claude.md", "agents.md",
               # The held-command rules and the coordinator's restart moved here from
               # skills/coordinate/SKILL.md (session 42, KIT-133), so they keep a rules review.
               "skills/watch-workers/skill.md", "skills/handoff/skill.md")
RULES_PATTERNS = (re.compile(r"agents/[^/]+-reviewer\.md"),)   # the reviewer agents
RULES_PATTERN_FOLDERS = ("agents/",)

# ---------------------------------------------------------------- files a later session loads or runs
# These lists refuse nothing any more: a Codex worker may change every file a Claude worker may
# (decision 113; the hand-off's codex-refused now refuses only symlinks). The review sizer
# (2026-12-12-review-size.py) still reads them as the files a later session loads or runs, so a
# change to one gets a rules-sized review. The names stay so its import keeps working.
CODEX_REFUSED_TOP_FOLDERS = ("skills/", "bots/", "agents/")             # at the top only (hooks/ is below, at any depth)
CODEX_REFUSED_ANY_FOLDERS = (".github/", ".codex/", ".claude/", ".husky/", ".githooks/",  # at any depth
                             ".vscode/", ".claude-plugin/",
                             # Any hooks/ folder (a template's pre-push, say), app code too: fix
                             # round 1 of PR #80 chose the wider fence over guessing which is which.
                             "hooks/")
CODEX_REFUSED_NAMES = (                                                          # in any folder
    "claude.md", "agents.md", "skill.md",
    "pre-push",                                # a git hook by its name, wherever it sits
    ".mcp.json", ".envrc",                     # loaded, or run, by a later session outside the sandbox
    ".gitmodules",                             # its URLs, followed by a later submodule update
    "lefthook.yml", "lefthook.yaml", ".lefthook.yml", ".lefthook.yaml", "lefthook-local.yml",
    ".pre-commit-config.yaml", ".pre-commit-config.yml",
)
CODEX_REFUSED_SUFFIXES = (".rules",)
# Shapes of a secret in an added line of a Codex worker's change: the hand-off refuses the change
# (the coordinator's decision, 11 Dec 2026). A Codex worker reads files anywhere the Mac's user can,
# so this stops a secret it read landing in a commit. Its twin is SECRET_SHAPED in
# hooks/2026-12-06-hook-check.sh: keep the two in step (the hook stands alone, so they cannot share code).
CODEX_SECRET_SHAPES = (
    ("a private key", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
    ("a GitHub token", re.compile(r"\b(gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})")),
    ("an OpenAI or Anthropic key", re.compile(r"\bsk-(ant-)?[A-Za-z0-9_-]{20,}")),
    ("an AWS access key id", re.compile(r"\b(AKIA|ASIA)[0-9A-Z]{16}\b")),
    ("a Slack token", re.compile(r"\bxox[abprs]-[A-Za-z0-9-]{10,}")),
    ("a Google API key", re.compile(r"\bAIza[0-9A-Za-z_-]{30,}")),
    ("a JSON web token", re.compile(r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_.-]{10,}")),
    ("a bearer token", re.compile(r"(?i)\bbearer\s+[A-Za-z0-9._~+/=-]{20,}")),
    # A quoted literal (password = "...", "token": "..."), or an env-file line (API_TOKEN=...).
    ("a password or token value", re.compile(
        r"(?i)(password|passwd|secret|token|api[_-]?key)[\"']?\s*[:=]\s*[\"'][^\s\"']{12,}[\"']")),
    ("a password or token value", re.compile(
        r"(?i)^\s*(export\s+)?[A-Za-z0-9_]*(password|passwd|secret|token|api_key)[A-Za-z0-9_]*=[\"']?[^\s\"'.$({]{12,}")),
    # An unquoted value in any case: password=..., token: ... (YAML), secret = ... A value with a
    # dot, $, a bracket or a call in it is a reference (process.env.X, ${X}, getToken()), so it
    # passes; the value must end the line or be followed by , or ; or a # comment.
    ("a password or token value", re.compile(
        r"(?i)(password|passwd|secret|token|api[_-]?key)[A-Za-z0-9_]*[\"']?\s*[:=]\s*"
        r"[A-Za-z0-9_+/=~!@%^&*-]{12,}\s*([,;]|\s#|$)")),
)
# The workers' own Codex home (decision 66): never ~/.codex. The one place the kit names it.
CODEX_WORKERS_HOME = "codex-workers-home"          # under the state base, ~/.zeroe-agentic
# Where Orca keeps its Codex runtimes, one folder per version; the newest one's bin/codex is used.
CODEX_RUNTIMES = "~/Library/Application Support/orca/agent-runtimes/codex"
ORCA_CODEX_ACCOUNTS = Path("Library/Application Support/orca/codex-accounts")
GIT_TIMEOUT = 120

RUN_ID_RE = re.compile(r"^[A-Za-z0-9_.-]{1,80}$")
ORCA_TIMEOUT = 60
CONTROL_FILE = "codex-control.json"


class ReadFailed(Exception):
    """The usage could not be read, or held no usage for Claude."""


# ---------------------------------------------------------------- reading

def state_base():
    return Path(os.environ.get("ZEROE_AGENTIC_DIR") or Path(os.path.expanduser("~")) / ".zeroe-agentic")


def today():
    return datetime.now(timezone.utc).strftime("%Y-%m-%d")


# ---------------------------------------------------------------- the personal layer (decision 69)

PROFILE_PY = Path(__file__).resolve().parent / "2026-12-11-profile.py"
# Used only when the reader itself cannot be loaded (a broken install): the safest values, the
# reader's own defaults for the pace cap, and no credits.
PROFILE_FALLBACK = {"limits.paceFrom": 60, "limits.maxWorkers": 3, "credits.reserveUsd": None,
                    "limits.homeStart": 85, "limits.workerStart": 85, "accounts": None}
_profile = None


def profile():
    """The person's profile as the kit's reader gives it, read once per run of this script."""
    global _profile
    if _profile is None:
        try:
            import importlib.util
            spec = importlib.util.spec_from_file_location("zeroe_profile", str(PROFILE_PY))
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)
            _profile = mod.load()
        except Exception as e:   # a reader that cannot run: the safe fallback, and one item
            _profile = {"path": None, "settings": dict(PROFILE_FALLBACK), "refused": [], "settle": [],
                        "needs_you": [{"id": "profile:unreadable:%s" % today(), "kind": "owner-step",
                                       "blocking": False,
                                       "title": "The kit's profile reader could not run (%s), so no credits are "
                                                "spent and the default pace holds" % e.__class__.__name__}]}
    return _profile


def setting(key):
    s = profile()["settings"]
    return s[key] if key in s else PROFILE_FALLBACK.get(key)


def credit_reserve():
    """USD kept under Claude's spend limit for the coordinator (decision 63), or None: no credits."""
    return setting("credits.reserveUsd")


def pace_from_setting():
    return setting("limits.paceFrom")


def default_max_workers():
    return setting("limits.maxWorkers")


def profile_json():
    """What every answer shows of the profile: where it is, the settings this script uses, and
    what was refused. homeStart and workerStart are applied by `pick` when the profile names more
    than one account; decide-start alone keeps decision 53's START_LIMIT for the account it reads."""
    p = profile()
    several = len(accounts()) > 1
    return {"path": p.get("path"), "credit_reserve": credit_reserve(), "pace_from": pace_from_setting(),
            "max_workers_default": default_max_workers(),
            "start_limits": {"home": setting("limits.homeStart"), "worker": setting("limits.workerStart"),
                             "applied": several,
                             "why": ("applied by pick, which reads every account (decisions 58 and 60)" if several
                                     else "one account: decision 53's %d%% holds alone (G66)" % START_LIMIT)},
            "refused": [r.get("key") for r in p.get("refused") or []]}


def raw_answer(from_file=None, *, agent=None):
    """The parsed JSON answer of `orca account list --json`, or of the stand-in file."""
    if from_file:
        try:
            text = Path(from_file).read_text(encoding="utf-8")
        except OSError as e:
            raise ReadFailed("could not read %s (%s)" % (from_file, e.__class__.__name__))
    else:
        try:
            args = ["orca", "account", "list"] + (["--agent", agent] if agent else [])
            p = subprocess.run(args + ["--json"], capture_output=True, text=True,
                               timeout=ORCA_TIMEOUT)
        except (OSError, subprocess.TimeoutExpired) as e:
            raise ReadFailed("orca account list could not run (%s)" % e.__class__.__name__)
        if p.returncode != 0:
            # Orca's own error text goes to stderr only, never into a needs-you title.
            last = (p.stderr or p.stdout or "").strip().splitlines()
            e = ReadFailed("orca account list failed (exit %d)" % p.returncode)
            e.detail = clean(last[-1] if last else "no message", 200)
            raise e
        text = p.stdout
    try:
        return json.loads(text)
    except ValueError:
        raise ReadFailed("the usage answer is not JSON")


REASON_MAX = 2000   # a "not trusted" reason: cleaned, but long enough for its folder list (KIT-312)


def clean(text, limit=120):
    text = re.sub(r"[\x00-\x1f\x7f-\x9f]", " ", str(text))
    return text if len(text) <= limit else text[:limit - 1] + "…"


def percent(window):
    if not isinstance(window, dict):
        return None
    v = window.get("usedPercent")
    if isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v):
        return None
    return float(v)


def reset_time(window):
    """resetsAt as an aware UTC datetime: epoch milliseconds (as Orca gives it), epoch seconds,
    or an ISO time. None when absent or not readable."""
    if not isinstance(window, dict):
        return None
    return parse_time(window.get("resetsAt"))


def parse_time(v):
    """A time Orca gives (epoch milliseconds, epoch seconds or ISO) as an aware UTC datetime, or None."""
    try:
        if isinstance(v, bool):
            return None
        if isinstance(v, (int, float)) and math.isfinite(v) and v > 0:
            return datetime.fromtimestamp(v / 1000.0 if v > 1e11 else v, timezone.utc)
        if isinstance(v, str) and v.strip():
            t = datetime.fromisoformat(v.strip().replace("Z", "+00:00"))
            return t if t.tzinfo else t.replace(tzinfo=timezone.utc)
    except (ValueError, OverflowError, OSError):
        return None
    return None


def iso(t):
    return t.strftime("%Y-%m-%dT%H:%M:%SZ") if t else None


def num(v):
    return float(v) if isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v) else None


def extra_state(extra, credits_allowed=True):
    """off, used-up (both blocked), room or unknown (both: credits could be spent). For Claude
    (credits_allowed), credits are usable only with room above the profile's credit reserve
    (decision 63), and never when the profile sets none; Codex never has usable credits."""
    spent = limit = None
    if not isinstance(extra, dict) or not isinstance(extra.get("enabled"), bool):
        st = "unknown"
    else:
        spent, limit = num(extra.get("spent")), num(extra.get("spendLimit"))
        if not extra["enabled"]:
            st = "off"
        elif spent is None or limit is None:
            st = "unknown"
        elif spent < limit:
            st = "room"
        else:
            st = "used-up"
    room_left = limit - spent if st == "room" else None
    reserve = credit_reserve() if credits_allowed else None
    usable = bool(reserve is not None and room_left is not None and room_left > reserve)
    return {"state": st, "could_spend": st in ("room", "unknown"), "spent": spent, "spend_limit": limit,
            "room_left": room_left, "reserve": reserve,
            "no_reserve": bool(credits_allowed and reserve is None),
            "credits_usable": usable, "within_reserve": st == "room" and reserve is not None and not usable}


def band_of(figure):
    name = BANDS[0][1]
    for start, n in BANDS:
        if figure >= start:
            name = n
    return name


def is_stale(window, limits, resets, now=None):
    """True when the window's reading was taken before its resetsAt and now is past it. The
    reading's time is the window's own updatedAt, else the plan's (Orca gives it per plan, as the
    usage footer reads it). With no readable updatedAt or resetsAt it is never stale: a reading of
    unknown age is read as it is."""
    updated = parse_time(window.get("updatedAt")) or parse_time(limits.get("updatedAt"))
    if updated is None or resets is None:
        return False
    return updated < resets <= (now or datetime.now(timezone.utc))


def plan_reading(limits, credits_allowed=True, now=None):
    """One plan's figures, or None when it holds no usedPercent at all."""
    if not isinstance(limits, dict):
        return None
    windows = {}
    for key in ("session", "weekly"):
        w = limits.get(key)
        p = percent(w)
        if p is not None:
            resets = reset_time(w)
            observed = parse_time(w.get("updatedAt")) or parse_time(limits.get("updatedAt"))
            now = now or datetime.now(timezone.utc)
            stale = is_stale(w, limits, resets, now)
            if not credits_allowed and observed is not None:
                stale |= not 0 <= (now - observed).total_seconds() <= READING_MAX_AGE
            # A reading taken before its reset, read after the reset, is out of date: the window
            # has reset, so it counts as 0% (KIT-25; on 11 Dec 2026 a 100% from before the reset
            # held work after it).
            windows[key] = {"used_percent": 0.0 if stale and credits_allowed else p,
                            "resets_at": None if stale and credits_allowed else resets,
                            "stale": stale}
    if not windows:
        return None
    figure = max(w["used_percent"] for w in windows.values())
    resets = [w["resets_at"] for w in windows.values() if w["resets_at"]]
    return {"figure": figure, "band": band_of(figure), "windows": windows,
            "soonest_reset": min(resets) if resets else None,
            "extra_usage": extra_state(limits.get("extraUsage"), credits_allowed)}


def plan_json(p):
    if p is None:
        return None
    return {"figure": p["figure"], "band": p["band"],
            "session": (p["windows"].get("session") or {}).get("used_percent"),
            "weekly": (p["windows"].get("weekly") or {}).get("used_percent"),
            "resets_at": {k: iso(w["resets_at"]) for k, w in p["windows"].items()},
            "soonest_reset": iso(p["soonest_reset"]), "extra_usage": p["extra_usage"],
            "stale": sorted(k for k, w in p["windows"].items() if w["stale"])}


def control_proved(run):
    """(proved, why). Require the proof for this Orca path and version without running a CLI."""
    if not run:
        return False, "no run given, so no Codex control can be read; not proved"
    if not RUN_ID_RE.match(run):
        return False, "not a run id, so no Codex control can be read; not proved"
    path = state_base() / "coordinator" / run / CONTROL_FILE
    try:
        if path.is_symlink() or not path.is_file():
            return False, "the Codex control is not proved yet (no %s in the run's folder)" % CONTROL_FILE
        data = json.loads(path.read_text(encoding="utf-8")[:100000])
    except (OSError, ValueError):
        return False, "the Codex control file could not be read; not proved"
    if isinstance(data, dict) and data.get("proved") is True:
        paths = codex_paths()
        if not paths["binary"]:
            return False, CODEX_RUNTIME_REQUIRED
        if (data.get("codex_binary") != paths["binary"]
                or data.get("codex_version") != "codex-cli " + paths["version"]):
            return False, "Codex control not proved for this Orca binary and version. Repeat the control checks."
        return True, "the Codex control is proved (%s)" % CONTROL_FILE
    return False, "the Codex control file does not say it is proved"


def read_usage(from_file=None, run=None, *, allow_codex_only=False, now=None):
    """The reading as a dict, or raises ReadFailed."""
    ans = raw_answer(from_file)
    root = ans.get("result") if isinstance(ans, dict) and isinstance(ans.get("result"), dict) else ans
    limits = root.get("rateLimits") if isinstance(root, dict) else None
    if not isinstance(limits, dict):
        raise ReadFailed("the usage answer has no rateLimits")
    claude = plan_reading(limits.get("claude"), now=now)
    codex = plan_reading(limits.get("codex"), credits_allowed=False, now=now)
    if claude is None and not (allow_codex_only and codex is not None):
        raise ReadFailed("the usage answer has no usage for Claude")
    proved, why = control_proved(run)
    resets = [p["soonest_reset"] for p in (claude, codex) if p and p["soonest_reset"]]
    return {"claude": claude, "codex": codex, "codex_control": {"proved": proved, "why": why},
            "soonest_reset": min(resets) if resets else None}


# ---------------------------------------------------------------- the rules-task test

def norm_entry(entry):
    """(path in lower case, is a folder, readable). The '(new)' mark and a leading ./ go."""
    e = re.sub(r"\s*\(new\)\s*$", "", entry.strip(), flags=re.I).strip().replace("\\", "/")
    while e.startswith("./"):
        e = e[2:]
    if e in ("", "."):
        return "", True, True     # the top folder
    readable = not (e.startswith("/") or e.startswith("~") or ".." in e.split("/"))
    return e.lower(), e.endswith("/"), readable


def rules_hits(files):
    """The entries of a file list that make it a rules task. An empty list is one."""
    entries = [f for f in (files or []) if f and f.strip()]
    if not entries:
        return ["(no file list, so it cannot be ruled out)"]
    hits = []
    for entry in entries:
        e, folder, readable = norm_entry(entry)
        if not readable:
            hits.append(entry.strip())
            continue
        if folder:
            roots = RULES_FOLDERS + RULES_FILES + RULES_PATTERN_FOLDERS
            if any(r.startswith(e) or e.startswith(r) for r in roots):
                hits.append(entry.strip())
            continue
        name = e.rsplit("/", 1)[-1]
        # The state helper drops a folder's trailing slash (`hooks/` arrives as `hooks`), so an
        # entry that names a folder holding a rules path counts too.
        roots = RULES_FOLDERS + RULES_FILES + RULES_PATTERN_FOLDERS
        if (any(r.startswith(e + "/") for r in roots) or name in RULES_NAMES or e in RULES_FILES or any(e.startswith(r) for r in RULES_FOLDERS)
                or any(p.fullmatch(e) for p in RULES_PATTERNS)):
            hits.append(entry.strip())
    return hits


def split_files(text):
    return [f.strip() for f in (text or "").split(",") if f.strip()]


# ---------------------------------------------------------------- a Codex worker's change

HERE = Path(__file__).resolve().parent
WORKSPACE_SH = HERE / "2026-12-06-workspace.sh"
STATE_PY = HERE / "2026-12-06-round-state.py"


class GitFailed(Exception):
    """git could not read the workspace, or its config names a program git could run."""


def state_helper():
    """The round's state helper as a module, for its safe_git: one home for the safe options."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("zeroe_round_state", str(STATE_PY))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def workspace_git(ws, args, env=None):
    """git in a worker's workspace, as the kit's safe git calls run it: first the workspace
    helper's repo_config_runs_nothing (G98), then the state helper's safe_git options. Returns
    stdout as bytes, or raises GitFailed."""
    p = subprocess.run(["/bin/bash", "-c", '. "$1" && repo_config_runs_nothing "$2"', "_",
                        str(WORKSPACE_SH), str(ws)], capture_output=True, text=True, timeout=GIT_TIMEOUT)
    if p.returncode != 0:
        raise GitFailed(p.stderr.strip() or "the repo's config could not be checked")
    try:
        q = subprocess.run(state_helper().safe_git(str(ws)) + list(args), capture_output=True,
                           timeout=GIT_TIMEOUT, env=env)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise GitFailed("git failed: %s" % e.__class__.__name__)
    if q.returncode != 0:
        raise GitFailed("git %s failed: %s" % (args[0], q.stderr.decode("utf-8", "replace").strip()[:300]))
    return q.stdout


def changed_paths(ws):
    """Every changed, new or ignored file in the workspace, from git status with every untracked
    file listed (a new folder is not folded into one line) and ignored files shown. A rename
    gives both names."""
    out = workspace_git(ws, ["status", "--porcelain", "-z", "--untracked-files=all", "--ignored",
                             "--ignore-submodules=all"])
    parts = out.decode("utf-8", "surrogateescape").split("\0")
    paths, i = [], 0
    while i < len(parts):
        entry = parts[i]
        i += 1
        if len(entry) < 4:
            continue
        xy, path = entry[:2], entry[3:]
        paths.append(path)
        if "R" in xy or "C" in xy:      # the next field is the old name
            if i < len(parts) and parts[i]:
                paths.append(parts[i])
            i += 1
    return paths


def links_on_path(ws, path):
    """True when the path, or any folder on the way to it inside the workspace, is a symlink."""
    parts = path.replace("\\", "/").rstrip("/").split("/")
    return any(os.path.islink(os.path.join(ws, *parts[:i])) for i in range(1, len(parts) + 1))


def cmd_codex_refused(ws):
    """Print each changed path that is, or sits under, a symlink. Exit 1 when there is one, 3 when
    git cannot read the workspace (fails closed), 0 when there is none. No path is refused for what
    it is any more (decision 113): a Codex worker may change every file a Claude worker may. A
    symlink stays refused because a link can point a file a later session loads at text the review
    never sees (the coordinator's ruling, session 187). Hook files need no refusal: the hand-off
    runs every git call with hooks off and pushes with the kit's own hooks folder."""
    if not Path(ws).is_dir():
        print("codex-refused: no such workspace: %s" % ws, file=sys.stderr)
        return 3
    try:
        hits = sorted({p for p in changed_paths(ws) if links_on_path(ws, p)})
    except (GitFailed, OSError, subprocess.TimeoutExpired) as e:
        print("codex-refused: %s, so the change is refused" % e, file=sys.stderr)
        return 3
    for h in hits:
        print(h)
    if hits:
        print("codex-refused: %d symlink(s) in the change" % len(hits), file=sys.stderr)
        return 1
    return 0


def secret_hits(diff_text):
    """(file, shape) for each added line of a unified diff that looks like a secret."""
    hits, current = [], "?"
    for line in diff_text.splitlines():
        if line.startswith("+++ "):
            current = line[6:] if line.startswith("+++ b/") else line[4:]
            continue
        if not line.startswith("+"):
            continue
        for what, rx in CODEX_SECRET_SHAPES:
            if rx.search(line[1:]):
                hits.append((current, what))
                break
    return hits


def cmd_codex_secrets(ws):
    """Scan the lines the workspace adds against HEAD, new files included, for CODEX_SECRET_SHAPES.
    It stages into a throwaway index, never the workspace's own. Prints "<file>: <what>" for each
    hit (never the line itself). Exit 1 on a hit, 3 when git fails, 0 when clean."""
    import tempfile
    if not Path(ws).is_dir():
        print("codex-secrets: no such workspace: %s" % ws, file=sys.stderr)
        return 3
    with tempfile.TemporaryDirectory(prefix="zeroe-codex-secrets.") as tmp:
        env = dict(os.environ, GIT_INDEX_FILE=os.path.join(tmp, "index"))
        try:
            workspace_git(ws, ["read-tree", "HEAD"], env=env)
            workspace_git(ws, ["add", "-A"], env=env)
            diff = workspace_git(ws, ["diff", "--cached", "--no-ext-diff", "--no-textconv", "--text",
                                      "--no-color", "-U0", "HEAD"], env=env)
        except (GitFailed, OSError, subprocess.TimeoutExpired) as e:
            print("codex-secrets: %s, so the change is refused" % e, file=sys.stderr)
            return 3
    hits = secret_hits(diff.decode("utf-8", "replace"))
    for f, what in hits:
        print("%s: %s" % (f, what))
    if hits:
        print("codex-secrets: %d added line(s) look like a secret" % len(hits), file=sys.stderr)
        return 1
    return 0


REPORT_MAX = 20000      # bytes: a Codex worker's final message is a few lines


def parse_report(text):
    """A Codex worker's final message, in exactly one of the doc's two forms ("How a Codex worker
    works"). Returns {"kind": "done", "changed": [...], "summary": "..."} or {"kind": "blocked",
    "question": "..."}; raises ValueError saying why when it is neither."""
    if any((ord(c) < 32 and c not in "\n\t") or ord(c) == 127 for c in text):
        raise ValueError("it holds control characters")
    lines = [l.rstrip() for l in text.strip("\n").split("\n")]
    while lines and not lines[0].strip():
        lines.pop(0)
    if not lines:
        raise ValueError("it is empty")
    head, rest = lines[0], lines[1:]
    if head == "CODEX WORKER BLOCKED":
        if not rest or not rest[0].startswith("Question:"):
            raise ValueError('a BLOCKED report goes on with a "Question:" line')
        question = "\n".join([rest[0][len("Question:"):].strip()] + rest[1:]).strip()
        if not question:
            raise ValueError("its question is empty")
        return {"kind": "blocked", "question": question}
    if head != "CODEX WORKER DONE":
        raise ValueError('its first line is not "CODEX WORKER DONE" or "CODEX WORKER BLOCKED"')
    if not rest or not rest[0].startswith("Changed:"):
        raise ValueError('a DONE report goes on with a "Changed:" line')
    changed, i = [], 0
    first = rest[0][len("Changed:"):].strip()
    if first:
        changed.append(first)
    i = 1
    while i < len(rest) and not rest[i].startswith("Summary:"):
        if rest[i].strip():
            changed.append(rest[i].strip())
        i += 1
    if i == len(rest):
        raise ValueError('a DONE report ends with a "Summary:" line')
    summary = "\n".join([rest[i][len("Summary:"):].strip()] + rest[i + 1:]).strip()
    if not changed:
        raise ValueError("it names no changed file")
    if not summary:
        raise ValueError("its summary is empty")
    if any(l.startswith(("CODEX WORKER", "Changed:", "Summary:")) for l in rest[i + 1:]):
        raise ValueError("it holds more than one report")
    return {"kind": "done", "changed": changed, "summary": summary}


def cmd_codex_report(path):
    """Read a Codex worker's final message from a file, as data. Prints its parts as JSON. Exit 0
    for a DONE report, 4 for a BLOCKED one, 1 when it is neither form, is too long, cannot be
    read, or holds a secret shape (it would go into the pull request's description)."""
    try:
        raw = Path(path).read_bytes()
    except OSError as e:
        print("codex-report: cannot read %s: %s" % (path, e.__class__.__name__), file=sys.stderr)
        return 1
    if len(raw) > REPORT_MAX:
        print("codex-report: the report is longer than %d bytes" % REPORT_MAX, file=sys.stderr)
        return 1
    try:
        text = raw.decode("utf-8")
        report = parse_report(text)
    except (UnicodeDecodeError, ValueError) as e:
        print("codex-report: not a Codex worker's report: %s" % e, file=sys.stderr)
        return 1
    shapes = sorted({what for what, rx in CODEX_SECRET_SHAPES
                     if any(rx.search(l) for l in text.splitlines())})
    if shapes:
        print("codex-report: the report holds what looks like %s" % ", ".join(shapes), file=sys.stderr)
        return 1
    emit(report)
    return 0 if report["kind"] == "done" else 4


def version_key(name):
    return tuple(int(x) for x in name.split("."))


def orca_codex_home(explicit=None):
    """Validate one account home using the path Orca passes to its Codex terminal."""
    inherited = os.environ.get("CODEX_HOME")
    raw = explicit if explicit is not None else inherited
    if not isinstance(raw, str) or not raw or (inherited and inherited != raw):
        return None, "no unambiguous Orca Codex account home was supplied"
    root = Path.home().resolve() / ORCA_CODEX_ACCOUNTS
    path = Path(raw)
    try:
        account, leaf = path.relative_to(root).parts
        if (raw != str(path) or leaf != "home" or account == "system"
                or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,159}", account)
                or UNSAFE_PATH.search(raw) or "!" in raw
                or path.resolve(strict=True) != path or not path.is_dir()):
            raise ValueError()
    except (OSError, RuntimeError, ValueError):
        return None, "the supplied home is not an existing, direct Orca Codex account home"
    return path, None


CODEX_RUNTIME_REQUIRED = (
    "No safe Orca Codex runtime. Install Codex in Orca Settings > Agents and repeat the control checks. "
    "A terminal copy on PATH has no Orca account or sandbox proof."
)


def codex_paths(*, runtime_override=True):
    """{"home": the workers' Codex home, "binary": the newest Orca Codex runtime's bin/codex or
    None, "version": its folder name or None}. ZEROE_CODEX_RUNTIMES names another runtimes
    folder, for the tests."""
    override = os.environ.get("ZEROE_CODEX_RUNTIMES") if runtime_override else None
    runtimes = Path(os.path.expanduser(override or CODEX_RUNTIMES))
    best = None
    try:
        for d in runtimes.iterdir():
            if not re.fullmatch(r"[0-9]{1,4}(\.[0-9]{1,6}){1,3}", d.name):
                continue
            b = d / "bin" / "codex"
            if b.is_file() and os.access(str(b), os.X_OK) and (best is None or version_key(d.name) > version_key(best[0])):
                best = (d.name, b)
    except OSError:
        pass
    # These paths also enter shell commands. Never downgrade or search PATH on rejection.
    if best:
        binary = best[1]
        if (not binary.is_absolute() or UNSAFE_PATH.search(str(binary)) or "!" in str(binary)
                or any(p.is_symlink() for p in (runtimes, binary.parent.parent, binary.parent, binary))):
            best = None
    account, _ = orca_codex_home() if not override else (None, None)
    if account:
        home = str(account)
    elif override or not os.environ.get("CODEX_HOME"):
        home = str(state_base() / CODEX_WORKERS_HOME)
    else:
        home = None
    return {"home": home,
            "binary": str(best[1]) if best else None, "version": best[0] if best else None,
            "runtimes": str(runtimes)}


# ---------------------------------------------------------------- needs-you items

def needs_you(reading=None, error=None):
    """(items to add, ids to close). The profile reader's items (decision 69) come last, so the
    usage items keep their places."""
    day = today()
    fail_id = "usage:read-failed:%s" % day
    extra_id = "usage:claude-extra-usage:%s" % day
    p_items = [dict(i, title=clean(i.get("title"), 200)) for i in profile().get("needs_you") or []]
    p_settle = list(profile().get("settle") or [])
    if error is not None:
        return [{"id": fail_id, "kind": "failure", "blocking": True,
                 "title": clean("Usage could not be read, so nothing new starts: %s" % error, 200)}] + p_items, p_settle
    reserve_id = "usage:claude-credits-reserve:%s" % day
    codex_id = "usage:codex-limit:%s" % day
    items, settle = [], [fail_id]
    claude = reading["claude"]
    ex = claude["extra_usage"] if claude else extra_state(None)
    at_full = claude is not None and claude["figure"] >= FULL
    spent = spent_text(ex)
    if claude is None:
        items.append({"id": fail_id, "kind": "failure", "blocking": False,
                      "title": "Orca has no Claude usage observation. Claude starts are held."})
        settle.remove(fail_id)
    elif ex["state"] == "unknown":
        items.append({"id": extra_id, "kind": "owner-step", "blocking": False,
                      "title": clean("Claude extra usage could not be read, so no start goes on credits and a "
                                     "worker at 100% is stopped until the reset", 200)})
    elif at_full and ex["credits_usable"]:
        items.append({"id": extra_id, "kind": "owner-step", "blocking": False,
                      "title": clean("Claude is at 100%%, so work goes on credits: %s, USD %g kept for the "
                                     "coordinator (decision 63)" % (spent, ex["reserve"]), 200)})
    elif at_full and ex.get("no_reserve") and ex["state"] == "room":
        items.append({"id": extra_id, "kind": "owner-step", "blocking": False,
                      "title": clean("Claude is at 100%% and its extra usage has room (%s), but your profile "
                                     "sets no credit reserve (credits.reserveUsd), so no credits are spent and "
                                     "work stops until the reset" % spent, 200)})
    else:
        settle.append(extra_id)
    if at_full and ex["within_reserve"]:
        items.append({"id": reserve_id, "kind": "owner-step", "blocking": True,
                      "title": clean("%s: nothing new starts and running workers stop until the reset"
                                     % credits_note(ex), 200)})
    else:
        settle.append(reserve_id)
    codex = reading["codex"]
    problem = codex_observation_problem(codex)
    if problem:
        items.append({"id": "usage:codex-reading:%s" % day, "kind": "failure", "blocking": False,
                      "title": "Codex starts are held. %s." % problem})
    else:
        settle.append("usage:codex-reading:%s" % day)
    if not problem and codex["figure"] >= FULL:
        items.append({"id": codex_id, "kind": "owner-step", "blocking": False,
                      "title": clean("Codex is at %s%%, so Codex work stops until its reset, never on credits. "
                                     "Use your free usage reset if you want Codex work to go on now"
                                     % fmt(codex["figure"]), 200)})
    else:
        settle.append(codex_id)
    return items + p_items, settle + p_settle


def fmt(v):
    return "?" if v is None else ("%g" % v)


def spent_text(ex):
    """"spent X of Y", for a plan's extra-usage state: one wording everywhere."""
    return "spent %s of %s" % (fmt(ex["spent"]), fmt(ex["spend_limit"]))


# ---------------------------------------------------------------- the decisions

def codex_start_limit(codex):
    """Codex takes no new start from here: CODEX_START_LIMIT while its credits could be spent
    (always today: extraUsage is null), else 100% (decision 63)."""
    if codex_observation_problem(codex):
        return 0   # the independent review adapter uses this limit directly
    return CODEX_START_LIMIT if codex["extra_usage"]["could_spend"] else FULL


def codex_observation_problem(plan):
    if plan is None:
        return "no Codex usage could be read"
    stale = [key for key, window in plan["windows"].items() if window["stale"]]
    if stale:
        return "Orca's Codex reading is stale for %s" % " and ".join(stale)
    return None


def codex_route(reading):
    """(usable, why not). A Codex route (a new start or a hand-over) needs the control proved and a
    Codex reading below its start limit. A rules task may take it like any other (decision 113)."""
    if not reading["codex_control"]["proved"]:
        return False, "no Codex start: %s" % reading["codex_control"]["why"]
    codex = reading["codex"]
    problem = codex_observation_problem(codex)
    if problem:
        return False, problem
    limit = codex_start_limit(codex)
    if codex["figure"] >= limit:
        return False, ("Codex is at %s%%, at or past its start limit of %d%% (never credits on Codex)"
                       % (fmt(codex["figure"]), limit))
    return True, ""


def codex_full(reading):
    """Codex takes no new starts (at or past its start limit) while its control is proved:
    Claude takes starts up to 100% ("if Codex reaches 100% first, back to Claude"). The state
    helper's precheck calls it by this name."""
    c = reading["codex"]
    return reading["codex_control"]["proved"] and not codex_observation_problem(c) and c["figure"] >= codex_start_limit(c)


def claude_start_limit(reading):
    return FULL if codex_full(reading) else START_LIMIT


def credits_note(ex):
    """Why Claude's credits are not usable, for a hold or a stop."""
    if ex["within_reserve"]:
        return ("Claude's credits are within the coordinator's USD %g reserve (%s)"
                % (ex["reserve"], spent_text(ex)))
    if ex.get("no_reserve") and ex["state"] == "room":
        return ("Claude's extra usage has room (%s), but the profile sets no credit reserve "
                "(credits.reserveUsd), so no credits are spent" % spent_text(ex))
    return "Claude's extra usage is %s, so no credits" % ex["state"]


def on_credits(c, ex):
    return ("Claude is at %s%% with credits usable (%s, more than USD %g below the limit; "
            "decision 63)" % (fmt(c), spent_text(ex), ex["reserve"]))


def pace_cap(reading, max_workers, pace_from=None):
    """(cap, session figure): how many workers may run at once by the 5-hour window, or (None,
    figure) when the pace cap does not apply: no session reading, or at or past START_LIMIT, where
    the bands decide as before. Below pace_from the cap is max_workers; from it, one fewer, never
    below 1, so a one-worker run keeps its worker until the bands stop it. pace_from defaults to
    the profile's limits.paceFrom."""
    if pace_from is None:
        pace_from = pace_from_setting()
    w = reading["claude"]["windows"].get("session")
    if w is None:
        return None, None
    s = w["used_percent"]
    if s >= START_LIMIT:
        return None, s
    return (max_workers if s < pace_from else max(1, max_workers - 1)), s


def decide_start(reading, kind, files, running=None, max_workers=None, pace_from=None,
                 state_error=None):
    """The band's answer for a new start, then the pace cap (KIT-25) on a worker that would start
    on Claude, when the number of workers running is known. When the run's state cannot be read
    (state_error), that worker is held: the pace cap fails closed. The precheck calls it with no
    running count and no error, so it gets the bands alone."""
    action, reason, rules = band_start(reading, kind, files)
    if kind != "worker" or action != "start-claude":
        return action, reason, rules
    if state_error and running is None:
        return "hold", "pace: %s, so the running count is unknown and no worker starts" % state_error, rules
    if running is None:
        return action, reason, rules
    cap, s = pace_cap(reading, max_workers or default_max_workers(), pace_from)
    if cap is not None and running >= cap:
        return "hold", "pace: %d running, cap %d at %s%%" % (running, cap, fmt(s)), rules
    return action, reason, rules


def band_start(reading, kind, files):
    c = reading["claude"]["figure"]
    ex = reading["claude"]["extra_usage"]
    limit = claude_start_limit(reading)
    lifted = (" (Codex is past its start limit with its control proved, so Claude takes starts up to 100%)"
              if limit == FULL else "")
    if kind == "review":
        if c < limit:
            return "start-claude", "Claude is at %s%%, below %d%%%s" % (fmt(c), limit, lifted), []
        if ex["credits_usable"]:
            return "start-claude", "%s: the review starts on Claude" % on_credits(c, ex), []
        return "hold", ("Claude is at %s%%: no new reviews from %d%%, and %s; the review waits until Claude's "
                        "band allows it" % (fmt(c), limit, credits_note(ex))), []
    rules = rules_hits(files)
    if c < limit:
        return "start-claude", "Claude is at %s%%, below %d%%%s" % (fmt(c), limit, lifted), rules
    ok, why = codex_route(reading)
    if ok:
        return "start-codex", "Claude is at %s%%, at or past %d%%; new tasks go to Codex" % (fmt(c), limit), rules
    if ex["credits_usable"]:
        return "start-claude", "%s, and %s: the worker starts on Claude" % (on_credits(c, ex), why), rules
    if c >= FULL:
        head = "Claude is at %s%%: no new tasks" % fmt(c)
    else:
        head = "Claude is at %s%%: no new Claude workers from %d%%" % (fmt(c), limit)
    return "hold", "%s, %s, and %s" % (head, credits_note(ex), why), rules


def restart_after(plan):
    """When a stopped worker may restart: once every window of its plan at its limit has reset."""
    windows = plan["windows"].values()
    full = [w["resets_at"] for w in windows if w["used_percent"] >= FULL]
    if full and all(full):
        return max(full)
    return None


def decide_running_codex(reading):
    """A running Codex worker: never credits on Codex, so at 100% it never waits in place."""
    cx = reading["codex"]
    problem = codex_observation_problem(cx)
    if problem:
        return "go-on", "%s, so nothing can be decided for the Codex worker" % problem
    f = cx["figure"]
    if f < FULL:
        return "go-on", "Codex is at %s%%, below %d%%" % (fmt(f), FULL)
    ex = cx["extra_usage"]
    if ex["could_spend"]:
        return "worker-stop", ("Codex is at %s%% and its extra usage could be spent (%s), and Codex never uses "
                               "credits (decision 63), so the worker never waits in place: worker-stop with a "
                               "resume note, then restart with --retry-of after the reset" % (fmt(f), ex["state"]))
    return "wait-in-place", ("Codex is at %s%% and its extra usage is %s, so waiting spends nothing: it waits in "
                             "place for the reset" % (fmt(f), ex["state"]))


def decide_running(reading, files):
    c = reading["claude"]["figure"]
    rules = rules_hits(files)
    ok, why = codex_route(reading)
    if c < HANDOVER_FROM:
        return "go-on", "Claude is at %s%%, below %d%%" % (fmt(c), HANDOVER_FROM), rules
    if c < FULL and codex_full(reading):
        return "go-on", ("Claude is at %s%% and Codex is past its start limit: back to Claude, up to 100%%"
                         % fmt(c)), rules
    if ok:
        return "hand-over-codex", ("Claude is at %s%%: the worker hands over to Codex with a resume note"
                                   % fmt(c)), rules
    if c < FULL:
        return "go-on", ("Claude is at %s%% and the worker cannot hand over to Codex (%s): it goes on, and "
                         "decision 53's rule applies at 100%%" % (fmt(c), why)), rules
    ex = reading["claude"]["extra_usage"]
    if ex["credits_usable"]:
        return "go-on", ("%s, and the worker cannot hand over to Codex (%s): it goes on, on credits"
                         % (on_credits(c, ex), why)), rules
    if ex["could_spend"]:
        return "worker-stop", ("Claude is at %s%% and extra usage could be spent (%s), so waiting would spend "
                               "it; %s; the worker cannot hand over to Codex (%s): worker-stop with a resume "
                               "note, then restart with --retry-of after the reset"
                               % (fmt(c), ex["state"], credits_note(ex), why)), rules
    return "wait-in-place", ("Claude is at %s%% and extra usage is %s, so waiting spends nothing; the worker "
                             "cannot hand over to Codex (%s): it waits in place for the reset"
                             % (fmt(c), ex["state"], why)), rules


# ---------------------------------------------------------------- accounts (decisions 58, 60 and 77)
# Which Claude account each new worker, fix round and review starts on. The accounts, their roles
# and each worker account's Orca profile home come from the profile (decision 69); nothing here
# names an account or a path. See the header's "Accounts" part for the rules and the decisions.

EXPECTED_USE = {"worker": 2, "review": 1, "coordinator": 5}   # points of headroom a start needs
READING_MAX_AGE = 1800        # seconds: an older saved /usage screen is read again first (new-oq-1)
SCREENS_DIR = "usage-screens"  # under the state base: <account name>.txt, one saved /usage screen each
SCREEN_MAX_BYTES = 200000
MODELS_FILE = HERE / "2026-12-13-models.json"   # the model of each role (KIT-530): only it and the tests name one
START_EFFORTS = ("medium", "high")   # medium unless decision 56's raise rule applies
START_RAISE_FIX_ROUND = 3            # fix round 3: fix rounds 1 and 2 were both blocked (decision 56; fix-dispatch's round count 3)
START_AUTOCOMPACT = "300k"
COORDINATOR_EFFORT = "high"          # decision 56: the coordinator stays on high
COORDINATOR_AUTOCOMPACT = "500k"     # decision 65 (d): only a backstop; the restart comes first (KIT-64)
START_TITLE_RE = re.compile(r"[A-Za-z0-9 ._:#()-]{1,80}")   # a terminal title, for Orca and the effort line
START_TITLE_OUT = re.compile(r"[^A-Za-z0-9 ._:#()-]+")      # what terminal_title turns into a space
START_TITLE_RAW_MAX = 1000   # a longer --title is refused, not cut: no real task title is that long
UNSAFE_PATH = re.compile(r"[\"'$`\\\x00-\x1f\x7f]")
ANSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b\][^\x07]*\x07")
HEADING = re.compile(r"Current\s+(session|week\s*\(([^)\n]*)\))", re.I)
PCT_USED = re.compile(r"(\d{1,3}(?:\.\d+)?)\s*%\s*used", re.I)
RESETS = re.compile(r"Resets\s+([^\n\r]+)", re.I)
CREDITS = re.compile(r"\$\s*([\d,]+(?:\.\d+)?)\s*/\s*\$\s*([\d,]+(?:\.\d+)?)\s*spent", re.I)
RESET_TEXT = re.compile(
    r"^(?:(?P<mon>[A-Za-z]{3})[a-z]*\.?\s+(?P<day>\d{1,2})(?:,|\s+at|,\s*at)?\s+)?"
    r"(?P<h>\d{1,2})(?::(?P<m>\d{2}))?\s*(?P<ap>am|pm)\s*(?:\((?P<tz>[A-Za-z0-9_+/-]{1,60})\))?", re.I)
MONTHS = {m: i + 1 for i, m in enumerate(("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep",
                                            "oct", "nov", "dec"))}


def model_for(role, cmd):
    """The model MODELS_FILE gives a role, or None after one line naming the file: a missing or
    unreadable file, or a missing role, never falls back to a typed name (KIT-530, G37)."""
    try:
        got = json.loads(MODELS_FILE.read_text(encoding="utf-8")).get(role)
    except (OSError, ValueError, AttributeError):
        got = None
    if isinstance(got, str) and re.fullmatch(r"[A-Za-z0-9._-]{1,80}", got):
        return got
    print("usage: %s: %s is missing, unreadable or names no plain model for the role %r"
          % (cmd, MODELS_FILE, role), file=sys.stderr)
    return None


def accounts():
    """The profile's accounts, or one home account (the default, decision 69). With one, every
    start goes on it and decision 53 applies alone (G66)."""
    a = setting("accounts")
    if not isinstance(a, list) or not a:
        return [{"name": "home", "role": "home", "orcaProfileHome": None}]
    return a


def find_account(name):
    for a in accounts():
        if a["name"] == name:
            return a
    return None


def slug(name):
    return re.sub(r"[^A-Za-z0-9._-]+", "-", name).strip("-")[:40] or "account"


def config_dir(acct):
    """(path, problem): the account's Orca profile home, checked for a start command. None, None
    when the account has none (the home account by Orca's own default)."""
    home = acct.get("orcaProfileHome")
    if not home:
        if acct["role"] == "worker":
            return None, "the profile gives worker account %s no orcaProfileHome" % acct["name"]
        return None, None
    home = os.path.expanduser(home)
    if UNSAFE_PATH.search(home):
        return None, "account %s's orcaProfileHome holds a quote, $, backtick, backslash or control character" % acct["name"]
    if not os.path.isabs(home):
        return None, "account %s's orcaProfileHome is not an absolute path" % acct["name"]
    if not os.path.isdir(home):
        return None, "account %s's orcaProfileHome is not a folder" % acct["name"]
    return home, None


def tz_of(name):
    if name:
        try:
            from zoneinfo import ZoneInfo
            return ZoneInfo(name)
        except Exception:
            return None
    return datetime.now().astimezone().tzinfo


def parse_reset(text, taken):
    """A /usage "Resets ..." text ("7pm (Europe/London)", "Dec 15, 3:30pm (UTC)") as an aware UTC
    time after the reading was taken, or None when it cannot be read."""
    m = RESET_TEXT.match(text.strip())
    if not m:
        return None
    tz = tz_of(m.group("tz"))
    if tz is None:
        return None
    h, mi = int(m.group("h")), int(m.group("m") or 0)
    if not 1 <= h <= 12 or mi > 59:
        return None
    h = h % 12 + (12 if m.group("ap").lower() == "pm" else 0)
    local = taken.astimezone(tz)
    try:
        if m.group("mon"):
            mon = MONTHS.get(m.group("mon").lower())
            if mon is None:
                return None
            t = local.replace(month=mon, day=int(m.group("day")), hour=h, minute=mi, second=0, microsecond=0)
            if t < local - timedelta(days=1):
                t = t.replace(year=t.year + 1)
        else:
            t = local.replace(hour=h, minute=mi, second=0, microsecond=0)
            if t <= local:
                t += timedelta(days=1)
    except ValueError:
        return None
    return t.astimezone(timezone.utc)


def parse_screen(text, taken, now):
    """The text of Claude Code's /usage screen as one plan's reading, the shape plan_reading gives,
    or None (unreadable) unless it holds both the session and the weekly (all models) figure, and
    none of its figures is above 100%: a cut-off or reworded screen never counts. Windows for one
    model ("Current week (Fable)") are kept under `others` and shown, not counted: workers run on
    the worker model of MODELS_FILE. A window read before its reset and looked at after it counts as 0%,
    as for Orca's own readings (KIT-25)."""
    text = ANSI.sub("", text)
    heads = list(HEADING.finditer(text))
    windows, others = {}, {}
    for i, h in enumerate(heads):
        seg = text[h.end():heads[i + 1].start() if i + 1 < len(heads) else len(text)]
        pm = PCT_USED.search(seg)
        if not pm:
            continue
        p = float(pm.group(1))
        if p > 100:
            return None
        rm = RESETS.search(seg)
        resets = parse_reset(rm.group(1), taken) if rm else None
        stale = bool(resets and taken < resets <= now)
        w = {"used_percent": 0.0 if stale else p, "resets_at": None if stale else resets, "stale": stale}
        kind = h.group(1).lower()
        if kind == "session":
            windows.setdefault("session", w)
        elif (h.group(2) or "").strip().lower() == "all models":
            windows.setdefault("weekly", w)
        else:
            others.setdefault(clean(h.group(2).strip(), 30), w)
    if "session" not in windows or "weekly" not in windows:
        return None
    cm = CREDITS.search(text)
    if cm:
        extra = {"enabled": True, "spent": float(cm.group(1).replace(",", "")),
                 "spendLimit": float(cm.group(2).replace(",", ""))}
    elif re.search(r"(usage credits|extra usage)[^\n]{0,40}\b(off|disabled|not enabled)\b", text, re.I):
        extra = {"enabled": False, "spent": 0, "spendLimit": 0}
    else:
        extra = None
    figure = max(w["used_percent"] for w in windows.values())
    resets = [w["resets_at"] for w in windows.values() if w["resets_at"]]
    # Several accounts never start on credits (new-oq-4), so no reserve applies here.
    return {"figure": figure, "band": band_of(figure), "windows": windows, "others": others,
            "soonest_reset": min(resets) if resets else None,
            "extra_usage": extra_state(extra, credits_allowed=False)}


def screen_reading(acct, screens, now):
    """(plan, state, why). state: ok, missing (no saved screen, or older than READING_MAX_AGE:
    read it first) or unreadable (a fresh screen that does not parse)."""
    path = Path(screens) / ("%s.txt" % acct["name"])
    try:
        if path.is_symlink() or not path.is_file():
            return None, "missing", "no saved /usage screen for %s" % acct["name"]
        st = path.stat()
        taken = datetime.fromtimestamp(st.st_mtime, timezone.utc)
        age = (now - taken).total_seconds()
        if age > READING_MAX_AGE:
            return None, "missing", ("the saved /usage screen for %s is %d minutes old (over %d)"
                                     % (acct["name"], age // 60, READING_MAX_AGE // 60))
        if st.st_size > SCREEN_MAX_BYTES:
            return None, "unreadable", "the saved /usage screen for %s is too large" % acct["name"]
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError as e:
        return None, "unreadable", "the saved /usage screen for %s could not be read (%s)" % (acct["name"], type(e).__name__)
    plan = parse_screen(text, taken, now)
    if plan is None:
        return None, "unreadable", "the saved /usage screen for %s does not show both the session and the weekly (all models) figure, each at 100%% or less" % acct["name"]
    plan["taken_at"] = taken
    return plan, "ok", ""


def main_claude_dir():
    return Path(os.environ.get("ZEROE_MAIN_CLAUDE_DIR") or Path(os.path.expanduser("~")) / ".claude")


def read_settings(folder):
    try:
        p = Path(folder) / "settings.json"
        if p.stat().st_size > 1_000_000:
            return None
        d = json.loads(p.read_text(encoding="utf-8"))
        return d if isinstance(d, dict) else None
    except (OSError, ValueError):
        return None


def kit_check(cfg):
    """(ok, why): decision 58 part (4). The account's settings.json turns zeroe-agentic on and has
    the same hooks block as the main ~/.claude/settings.json."""
    mine, main = read_settings(cfg), read_settings(main_claude_dir())
    if mine is None:
        return False, "its settings.json cannot be read"
    if main is None:
        return False, "the main settings.json cannot be read, so its hooks cannot be compared"
    plugins = mine.get("enabledPlugins") if isinstance(mine.get("enabledPlugins"), dict) else {}
    if not any(k.split("@")[0] == "zeroe-agentic" and v is True for k, v in plugins.items()):
        return False, "its settings.json does not turn zeroe-agentic on"
    if mine.get("hooks") != main.get("hooks"):
        return False, "its settings.json hooks block differs from the main one"
    return True, ""


GITDIR_FILE_MAX = 4096   # a worktree record's gitdir file holds one path


def git_env():
    """The caller's environment with no GIT_* variable, so git reads only the folder it is given."""
    return {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}


def plain(path, kind):
    """True when the path is a regular file (kind "file") or a folder ("dir"), not a symlink."""
    try:
        mode = os.lstat(path).st_mode
    except OSError:
        return False
    return (mode & 0o170000) == (0o100000 if kind == "file" else 0o040000)


@functools.lru_cache(maxsize=64)
def registered_main_checkout(folder):
    """(main checkout, "") when the existing folder, a physical path, is a repo's main checkout or
    one of its registered worktrees; else (None, why). KIT-257: git's own answer is not enough,
    since a `.git` file (`gitdir:`) or a `.git` folder with a `commondir` file planted in any folder
    points git at another repo. So the folder counts only in the shapes a clone or `git worktree
    add` makes: the main checkout, whose `.git` is a real folder and is the common dir; or a linked
    worktree, whose `.git` is a regular file, whose git dir is `<common dir>/worktrees/<name>`, and
    whose record there (`gitdir`, a regular file) points back at this folder's `.git`. A symlink at
    any of those, or a record that cannot be read, counts as no match. A common dir not named
    `.git` (a bare repo, a --separate-git-dir) gives no main checkout. git runs through
    workspace_git, with no GIT_* variable from the caller."""
    try:
        out = workspace_git(folder, ["rev-parse", "--path-format=absolute", "--git-common-dir", "--git-dir"],
                            env=git_env())
    except (GitFailed, OSError, subprocess.TimeoutExpired):
        return None, "git cannot read it as a repo"
    lines = out.decode("utf-8", "replace").strip("\n").split("\n")
    if len(lines) != 2 or not all(os.path.isabs(x) for x in lines):
        return None, "git gave no clear git dir for it"
    common, gitdir = (os.path.realpath(x) for x in lines)
    if os.path.basename(common) != ".git":
        return None, "its repo's common dir is not a main checkout's .git"
    main, dotgit = os.path.dirname(common), os.path.join(folder, ".git")
    if folder == main:
        if plain(dotgit, "dir") and gitdir == common:
            return main, ""
        return None, "its .git is not a plain folder"
    if not plain(dotgit, "file"):
        return None, "its .git is not a plain file, as a worktree's is"
    records = os.path.join(common, "worktrees")
    if os.path.dirname(gitdir) != records or not plain(records, "dir") or not plain(gitdir, "dir"):
        return None, "its git dir is not a worktree record of the repo at %s" % main
    back = os.path.join(gitdir, "gitdir")
    if not plain(back, "file"):
        return None, "its worktree record has no plain gitdir file"
    try:
        with open(back, "rb") as f:
            target = f.read(GITDIR_FILE_MAX + 1).decode("utf-8", "strict").strip()
    except (OSError, UnicodeDecodeError):
        return None, "its worktree record's gitdir file cannot be read"
    if not target or len(target) > GITDIR_FILE_MAX or "\n" in target or "\0" in target:
        return None, "its worktree record's gitdir file does not hold one path"
    if not os.path.isabs(target):
        target = os.path.join(gitdir, target)   # git's worktree.useRelativePaths form
    if os.path.realpath(target) != dotgit:
        return None, "the repo at %s records that worktree at another folder" % main
    return main, ""


def workspaces_folders(main):
    """The folders the repo's linked worktrees sit in (each one's parent, physical), from
    `git worktree list` through workspace_git, or None when git cannot list them."""
    try:
        out = workspace_git(main, ["worktree", "list", "--porcelain", "-z"], env=git_env())
    except (GitFailed, OSError, subprocess.TimeoutExpired):
        return None
    folders = set()
    for field in out.decode("utf-8", "surrogateescape").split("\0"):
        raw = field[len("worktree "):] if field.startswith("worktree ") else ""
        if os.path.isabs(raw):
            path = os.path.realpath(raw)
            if path != main:
                folders.add(os.path.dirname(path))
    return folders


def home_and_above():
    """The home folder (physical) and every folder above it, up to `/`: never a workspaces folder."""
    out, cur = set(), os.path.realpath(os.path.expanduser("~"))
    while True:
        out.add(cur)
        up = os.path.dirname(cur)
        if up == cur:
            return out
        cur = up


def workspaces_root(st):
    """(root, why): the run's settings.workspaces_root, physical, read as workspace_in_root in
    2026-12-06-workspace.sh reads it: missing, null, false or empty means ~/orca/workspaces, and a
    leading `~/` is the home folder ($HOME). (None, why) when it is not an absolute path (KIT-312)."""
    settings = st.get("settings")
    raw = settings.get("workspaces_root") if isinstance(settings, dict) else None
    if raw is None or raw is False or raw == "":
        raw = "~/orca/workspaces"
    if not isinstance(raw, str) or "\0" in raw:
        return None, "its settings.workspaces_root is not a path"
    if raw.startswith("~/"):
        raw = os.path.join(os.path.expanduser("~"), raw[2:])
    if not os.path.isabs(raw):
        return None, "its settings.workspaces_root is not an absolute path"
    return os.path.realpath(raw), ""


def run_workspaces_folders(record, main):
    """(folders, note): the folders the run's recorded worktrees sit in (each one's parent,
    physical), from the `worktree` of every worker in the run's state.json (KIT-302), and a note
    on what was read for the "not trusted" reason. `record` is the run's state as run_record read
    it, once, for run_repo too (KIT-312). `git worktree list` forgets a workspace once it is
    removed; the run's record does not. A recorded worktree counts only when the run's own
    repo_path is this main checkout, and the path is absolute and already normal; when it still
    exists, a plain folder (not a symlink) that is a registered worktree of this main checkout; and
    its parent a plain folder (not a symlink) that is not the home folder or a folder above it (so
    not `/`), and is the run's settings.workspaces_root or inside it (KIT-312: so a stale record
    such as <home>/Documents/gone, checked only by its shape, lends no folder). Never a folder
    Orca's own settings name: the run's state is enough, and offline."""
    if not record:
        return set(), "not the run's state (no run given)"
    st, error = record
    if error:
        return set(), "not the run's state (%s)" % error
    rp = st.get("repo_path")
    if not isinstance(rp, str) or not os.path.isabs(rp) or not os.path.isdir(rp) \
            or registered_main_checkout(os.path.realpath(rp))[0] != main:
        return set(), "not the run's state (its repo_path is not this main checkout)"
    root, why = workspaces_root(st)
    if root is None:
        return set(), "not the run's state (%s)" % why
    workers = st.get("workers")
    never = home_and_above()
    folders = set()
    for w in (workers.values() if isinstance(workers, dict) else []):
        raw = w.get("worktree") if isinstance(w, dict) else None
        if not isinstance(raw, str) or not os.path.isabs(raw) or os.path.normpath(raw) != raw or "\0" in raw:
            continue
        if os.path.lexists(raw):
            if not plain(raw, "dir") or registered_main_checkout(os.path.realpath(raw))[0] != main:
                continue
        parent = os.path.dirname(raw)
        if parent == raw or not plain(parent, "dir"):
            continue
        folder = os.path.realpath(parent)
        if folder in never or folder == main or not (folder == root or folder.startswith(root + os.sep)):
            continue
        folders.add(folder)
    return folders, "the run's state (%d worktree folder%s)" % (len(folders), "" if len(folders) == 1 else "s")


def main_checkout(workspace, repo=None, run=None):
    """(main checkout, why): the main checkout whose trust a workspace takes (KIT-252), or None and
    why it takes none. Claude Code records a git worktree's trust under the repo's main checkout,
    not under the worktree's own path. An existing folder takes it only as one of the repo's
    registered worktrees or the main checkout itself (registered_main_checkout, KIT-257); one that
    is not in a repo gets nothing from `repo`. A folder that does not exist yet is a workspace
    about to be made from `repo`, the main checkout the run records: it takes `repo`'s main
    checkout only when it sits directly in that repo's workspaces folder or inside the main
    checkout (KIT-257). The workspaces folders are the parents of the repo's linked worktrees in
    `git worktree list`, and, with `run` (run_record's answer), of the worktrees the run's state
    records (KIT-302)."""
    if not workspace:
        return None, ""
    if os.path.lexists(workspace):
        if not os.path.isdir(workspace):
            return None, "it is not a folder"
        return registered_main_checkout(os.path.realpath(workspace))
    if not repo or not os.path.isdir(repo):
        return None, "it does not exist yet and no run names its repo"
    main, why = registered_main_checkout(os.path.realpath(repo))
    if main is None:
        return None, "the run's repo: %s" % why
    ws = os.path.realpath(workspace)
    if ws.startswith(main + os.sep):
        return main, ""
    git_folders = workspaces_folders(main)
    git_note = "git's worktree list" if git_folders is not None else \
        "not git's worktree list (git cannot list the worktrees of the run's repo at %s)" % main
    run_folders, run_note = run_workspaces_folders(run, main)
    folders = (git_folders or set()) | run_folders
    if os.path.dirname(ws) in folders:
        return main, ""
    return None, ("it does not exist yet and is neither directly in the workspaces folder of the run's repo (%s) "
                  "nor inside its main checkout; read %s and %s"
                  % (", ".join(sorted(folders)) or "it has no worktree yet", git_note, run_note))


def trust_answer(cfg, workspace, repo=None, run=None):
    """(True, False or None, why): has the account trusted the workspace folder, or a folder above
    it, in its .claude.json (G87)? Or, since KIT-252, the workspace's repo's main checkout or a
    folder above it, where Claude Code records a worktree's trust (main_checkout: git for an
    existing folder, `repo` for one not made yet). Never a sibling's trust. On False, `why` says
    why the main checkout's trust was not borrowed, when that is the reason ("" otherwise), cleaned
    of control characters and escapes, since it can hold a path read from a planted `.git` or from
    git (KIT-312). Read only; the trust question is the owner's click."""
    if not cfg or not workspace:
        return None, ""
    try:
        p = Path(cfg) / ".claude.json"
        if p.stat().st_size > 20_000_000:
            return None, ""
        projects = json.loads(p.read_text(encoding="utf-8")).get("projects")
    except (OSError, ValueError, AttributeError):
        return None, ""
    if not isinstance(projects, dict):
        return False, ""

    def trusted_from(paths):
        for start in dict.fromkeys(paths):
            cur = start
            while True:
                e = projects.get(cur)
                if isinstance(e, dict) and e.get("hasTrustDialogAccepted") is True:
                    return True
                up = os.path.dirname(cur)
                if up == cur:
                    break
                cur = up
        return False

    if trusted_from([os.path.abspath(workspace), os.path.realpath(workspace)]):
        return True, ""
    main, why = main_checkout(workspace, repo, run)
    if main is None:
        return False, clean("its repo's main checkout lends it no trust: %s" % why, REASON_MAX) if why else ""
    return trusted_from([os.path.abspath(main), os.path.realpath(main)]), ""


def trust_check(cfg, workspace, repo=None, run=None):
    """True, False, or None (not known): trust_answer without the reason."""
    return trust_answer(cfg, workspace, repo, run)[0]


def has_room(plan, limit, kind):
    need = EXPECTED_USE[kind]
    if plan["figure"] >= limit:
        return False, "at %s%%, at or past its start limit of %s%%" % (fmt(plan["figure"]), fmt(limit))
    ceiling = limit if kind == "coordinator" else FULL
    if ceiling - plan["figure"] < need:
        return False, ("at %s%%, with less than the %d points a %s needs" % (fmt(plan["figure"]), need, kind))
    return True, "at %s%%, below %s%% with room for a %s (%d points)" % (fmt(plan["figure"]), fmt(limit), kind, need)


def account_table(reading, screens, now):
    """One entry per account: its plan (or why there is none) and its start limit."""
    out = []
    for a in accounts():
        e = {"name": a["name"], "role": a["role"], "provider": "claude"}
        e["config_dir"], e["config_problem"] = config_dir(a)
        if a["role"] == "home":
            plan = reading["claude"]
            e.update(plan=plan, state="ok" if plan else "unreadable",
                     why="" if plan else "Orca has no Claude usage observation", source="orca account list",
                     limit=setting("limits.homeStart"))
        else:
            plan, state, why = screen_reading(a, screens, now)
            e.update(plan=plan, state=state, why=why, source="/usage screen", limit=setting("limits.workerStart"))
        out.append(e)
    return out


def entry_json(e, kind=None):
    p = e.get("plan")
    j = {"name": e["name"], "role": e["role"], "provider": e["provider"],
         "source": e["source"], "state": e["state"], "limit": e["limit"],
         "config_dir": e["config_dir"], "figure": p["figure"] if p else None,
         "session": (p["windows"].get("session") or {}).get("used_percent") if p else None,
         "weekly": (p["windows"].get("weekly") or {}).get("used_percent") if p else None,
         "soonest_reset": iso(p["soonest_reset"]) if p else None,
         "extra_usage": p["extra_usage"]["state"] if p else None,
         "stale": sorted(k for k, w in p["windows"].items() if w["stale"]) if p else []}
    if p and p.get("taken_at"):
        j["taken_at"] = iso(p["taken_at"])
    if p and p.get("others"):
        j["others"] = {k: w["used_percent"] for k, w in p["others"].items()}
    for k in ("room", "why", "kit", "trusted"):
        if k in e:
            j[k] = e[k]
    return j


def accounts_next_check(table, now):
    """One minute after the soonest future reset of any account at or past its start limit, so the
    next round moves work back as soon as room opens (decision 58 part 6)."""
    ts = []
    for e in table:
        p = e.get("plan")
        if not p:
            continue
        for w in p["windows"].values():
            if (not w["stale"] and w["used_percent"] >= min(e["limit"], START_LIMIT)
                    and w["resets_at"] and w["resets_at"] > now):
                ts.append(w["resets_at"])
    return min(ts) + timedelta(seconds=NEXT_CHECK_AFTER) if ts else None


TRUST_CHOICE = "Move from “No, exit” to “Yes, I trust this folder” before pressing Enter."


def trust_item(name, workspace, repo, run):
    folder = os.path.abspath(workspace)
    main = main_checkout(folder, repo, run)[0]
    key = os.path.basename(main or os.path.dirname(folder))
    return {"id": "trust:%s:%s" % (slug(name), slug(key)), "kind": "owner-step", "untrusted": True,
            "title": "Claude account %s has not trusted %s. %s"
                     % (clean(name, 40), clean(os.path.basename(main or folder), 48), TRUST_CHOICE)}


def choose(table, kind, workspace=None, exclude=None, repo=None, run=None):
    """The account for a start, by decision 58 part (2) with decision 60 and 77: the worker account
    with the most headroom below its limit, then the home account below its own. Marks each entry
    with room, why and (for worker accounts) the kit check. `repo` is the run's main checkout, for
    the trust of a workspace not made yet (KIT-252). Returns (entry or None, items)."""
    items = []
    workers, home = [], None
    for e in table:
        if exclude and e["name"] == exclude:
            e.update(room=False, why="the account the worker is on")
            continue
        if e["plan"] is None:
            e["room"] = False
            if e["state"] == "missing" and workspace and e["config_dir"]:
                e["trusted"] = trust_check(e["config_dir"], workspace, repo, run)
                if e["trusted"] is False:
                    item = trust_item(e["name"], workspace, repo, run)
                    items.append(item)
                    e["why"] = item["title"]
                elif e["trusted"] is None:
                    e["why"] = "Cannot verify folder trust for Claude account %s." % e["name"]
            continue
        if e["config_problem"]:
            e.update(room=False, why=e["config_problem"])
            items.append({"id": "account:profile:%s:%s" % (slug(e["name"]), today()), "kind": "owner-step",
                          "blocking": False, "title": clean("No start on account %s: %s" % (e["name"], e["config_problem"]), 200)})
            continue
        ok, why = has_room(e["plan"], e["limit"], kind)
        e.update(room=ok, why=why)
        if not ok:
            continue
        if e["role"] == "worker":
            good, kwhy = kit_check(e["config_dir"])
            e["kit"] = "ok" if good else kwhy
            if not good:
                e.update(room=False, why="its kit check failed: %s" % kwhy)
                items.append({"id": "account:kit:%s:%s" % (slug(e["name"]), today()), "kind": "failure",
                              "blocking": False,
                              "title": clean("No start on account %s: %s (decision 58 part 4)" % (e["name"], kwhy), 200)})
                continue
        trusted, twhy = trust_answer(e["config_dir"], workspace, repo, run)
        e["trusted"] = trusted
        if trusted is False:
            folder = os.path.abspath(workspace)
            e.update(room=False, why="it has not trusted %s or a folder above it (G87)%s"
                     % (os.path.basename(folder), "; " + twhy if twhy else ""))
            items.append(trust_item(e["name"], workspace, repo, run))
            continue
        if e["role"] == "worker":
            workers.append(e)
        else:
            home = e
    workers.sort(key=lambda e: e["plan"]["figure"])   # stable: profile order breaks a tie
    chosen = workers[0] if workers else home
    return chosen, items


def pick_claude(reading, kind, files, workspace, screens, now, running, max_workers, state_error, repo, run):
    """The account and the action for one new start. One account: decide_start alone, on it (G66).
    Several: read-first, start-claude on the chosen account, start-codex or hold. `repo` is the
    run's main checkout (run_repo), for the trust of a workspace not made yet (KIT-252)."""
    now = now or datetime.now(timezone.utc)
    screens = screens or str(state_base() / SCREENS_DIR)
    accts = accounts()
    out = {"kind": kind, "expected_use": EXPECTED_USE[kind], "need_read": [], "items": []}
    if len(accts) == 1 and kind != "coordinator":
        a = accts[0]
        cfg, problem = config_dir(a)
        if reading["claude"] is None:
            action, reason, rules = "hold", "Orca has no Claude usage observation", rules_hits(files)
        else:
            action, reason, rules = decide_start(reading, kind, files, running, max_workers, state_error=state_error)
        if problem and action == "start-claude":
            action, reason = "hold", "the one account cannot be started on: %s" % problem
        out.update(action=action, reason=reason, rules=rules, account=a["name"], role=a["role"], config_dir=cfg,
                   one_account=True, accounts=[], next_check=iso(next_check(reading, now)[0]))
    else:
        table = account_table(reading, screens, now)
        out["need_read"] = [e["name"] for e in table if e["state"] == "missing"]
        for e in table:
            if e["state"] == "unreadable":
                out["items"].append({"id": "account:unread:%s:%s" % (slug(e["name"]), today()), "kind": "failure",
                                     "blocking": False,
                                     "title": clean("Account %s is skipped for starts: %s" % (e["name"], e["why"]), 200)})
        rules = rules_hits(files) if kind == "worker" else []
        home = next((e for e in table if e["role"] == "home"), None)
        chosen, items = choose(table, kind, workspace, repo=repo, run=run)
        out["items"] += items
        out.update(one_account=len(accts) == 1, rules=rules, account=None, role=None, config_dir=None)
        if out["need_read"]:
            trust = [e["why"] for e in table if e["state"] == "missing" and e.get("trusted", True) is not True]
            out.update(action="read-first", reason=" ".join(trust + [
                "Read the /usage screen of %s after trust is confirmed, then pick again." % ", ".join(out["need_read"])]))
        elif kind == "review" and home and home["plan"] and home["plan"]["figure"] >= HANDOVER_FROM:
            out.update(action="hold", reason=("the home account is at %s%%: from %d%% requested reviews wait, whatever "
                                              "the worker accounts show (decision 60)" % (fmt(home["plan"]["figure"]), HANDOVER_FROM)))
        elif chosen is not None:
            out.update(action="start-claude", account=chosen["name"], role=chosen["role"], config_dir=chosen["config_dir"],
                       reason="account %s is %s" % (chosen["name"], chosen["why"]))
            if chosen["role"] == "home" and not out["one_account"]:
                out["reason"] += "; every worker account is past its limit or cannot be used, so the home account takes it as a backup"
            if kind == "worker":
                if state_error and running is None:
                    out.update(action="hold", reason="pace: %s, so the running count is unknown and no worker starts" % state_error)
                elif running is not None:
                    cap, s = pace_cap(dict(reading, claude=chosen["plan"]), max_workers or default_max_workers())
                    if cap is not None and running >= cap:
                        out.update(action="hold", reason="pace: %d running, cap %d at %s%% on account %s"
                                   % (running, cap, fmt(s), chosen["name"]))
        else:
            every = "; ".join("%s: %s" % (e["name"], e["why"]) for e in table)
            out.update(action="hold", reason="no Claude account has room (%s); no credits with several accounts"
                       % every)
        out["accounts"] = [entry_json(e) for e in table]
        out["next_check"] = iso(accounts_next_check(table, now))
    if out["one_account"] and out["action"] == "start-claude":
        t, twhy = trust_answer(out["config_dir"], workspace, repo, run)
        if t is False:
            folder = os.path.abspath(workspace)
            out["items"].append(trust_item(out["account"], workspace, repo, run))
            out.update(action="hold", reason="the one account has not trusted %s or a folder above it (G87)%s"
                       % (os.path.basename(folder), "; " + twhy if twhy else ""))
    held = out["action"] in ("hold", "read-first")
    for it in out["items"]:
        if it.pop("untrusted", False):
            it["blocking"] = held
    out["trusted"] = None
    if out.get("account") and out["action"] == "start-claude":
        out["trusted"] = trust_check(out["config_dir"], workspace, repo, run)   # True, or None: not checked
    return out


CODEX_MODEL = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,79}")


def pick_settings(run):
    settings = (run[0] or {}).get("settings") if run else None
    return settings if isinstance(settings, dict) else {}


def picked_codex_home(run, *, live=False):
    """Match the run and current terminal to the account Orca will actually dispatch."""
    configured = pick_settings(run).get("codex_home")
    if not live:
        return orca_codex_home(configured)
    try:
        result = raw_answer(agent="codex")["result"]
        selected = result["activeAccountId"]
        if (not isinstance(selected, str) or not selected or selected == "system"
                or result.get("activeAccountIdsByRuntime", {"host": selected}).get("host") != selected):
            raise ValueError()
        active, = [a for a in result["accounts"] if a["id"] == selected]
        if active.get("managedHomeRuntime", "host") != "host":
            raise ValueError()
    except (ReadFailed, KeyError, TypeError, ValueError, AttributeError):
        return None, "Orca did not identify a selected local Codex account"
    path = str(Path.home().resolve() / ORCA_CODEX_ACCOUNTS / selected / "home")
    if configured is not None and configured != path:
        return None, "the run and Orca name different Codex accounts"
    return orca_codex_home(path)


def codex_pick_entry(reading, run, live):
    plan = reading["codex"]
    problem = codex_observation_problem(plan)
    home, why = (None, problem) if problem else picked_codex_home(run, live=live)
    entry = {"name": home.parent.name if home else "Codex", "role": "orca", "provider": "codex",
             "plan": plan, "source": "orca account list", "state": "ok", "limit": START_LIMIT,
             "config_dir": str(home) if home else None, "room": False}
    if why:
        entry.update(state="unreadable", why=why)
    else:
        entry["room"], entry["why"] = has_room(plan, entry["limit"], "worker")
    return entry


def pick(reading, kind, files, workspace=None, screens=None, now=None, running=None, max_workers=None,
         state_error=None, repo=None, run=None, *, live=False, agent=None):
    """Compare an eligible Claude worker with Orca's selected Codex account."""
    now = now or datetime.now(timezone.utc)
    out = pick_claude(reading, kind, files, workspace, screens, now, running, max_workers, state_error, repo, run)
    if kind != "worker":
        out["line"] = pick_line(out)
        return out
    claude_start = out["action"] == "start-claude"
    if out["one_account"]:
        claude_entry, = account_table(reading, screens, now)
        claude_entry.update(limit=START_LIMIT, room=claude_start, why=out["reason"], trusted=out["trusted"])
        out["accounts"].append(entry_json(claude_entry))
    chosen = next((row for row in out["accounts"] if row["name"] == out["account"]), None)
    cx = codex_pick_entry(reading, run, live)
    if cx["room"] and state_error and running is None:
        cx.update(room=False, why="pace: %s, so the running count is unknown" % state_error)
    if cx["room"] and running is not None:
        cap = max_workers or default_max_workers()
        if running >= cap:
            cx.update(room=False, why="pace: %d running, cap %d" % (running, cap))
    model = pick_settings(run).get("codex_model")
    if model is not None and (not isinstance(model, str) or not CODEX_MODEL.fullmatch(model)):
        cx.update(room=False, why="the run's Codex worker model is invalid")
    out["accounts"].append(entry_json(cx))
    reset = accounts_next_check([cx], now)
    checks = [check for check in (parse_time(out["next_check"]), reset) if check]
    out["next_check"] = iso(min(checks)) if checks else None
    out.update(agent=None, model=None)
    if agent == "codex":
        claude_start = False
        out.update(need_read=[], items=[], action="hold", reason="Codex: %s" % cx["why"])
    if agent != "claude" and cx["room"] and (not claude_start or cx["plan"]["figure"] < chosen["figure"]):
        out.update(action="start-codex", agent="codex", account=cx["name"], role=cx["role"],
                   config_dir=cx["config_dir"], model=model, trusted=None, need_read=[],
                   reason="Codex is %s" % cx["why"])
    elif claude_start:
        out.update(agent="claude", model=model_for("worker", "pick"))
        if out["model"] is None:
            out.update(action="hold", agent=None, reason="the Claude worker model is unavailable")
    elif out["action"] != "read-first":
        if agent is None:
            out["reason"] += ". Codex: %s" % cx["why"]
        elif agent == "claude" and out["action"] == "start-codex":
            out["reason"] = "Claude is at its start limit and only Claude was requested"
        out.update(action="hold",
                   account=None, role=None, config_dir=None, trusted=None)
    for item in out["items"]:
        if item["id"].startswith("trust:"):
            item["blocking"] = out["action"] in ("hold", "read-first")
    out["provider"] = out["agent"]
    out["line"] = pick_line(out)
    return out


def pick_line(out):
    head = "%s pick: %s" % (out["kind"], out["action"])
    if out.get("account"):
        head += " on %s" % out["account"]
    accts = "; ".join("%s %s%s" % (a["name"], ("%s%%" % fmt(a["figure"])) if a["figure"] is not None else "no reading",
                                  "" if a.get("room") is None else (" room" if a["room"] else " no room"))
                      for a in out.get("accounts") or [])
    return "%s (expected use %d points%s). %s" % (head, out["expected_use"], "; " + accts if accts else "", out["reason"])


def decide_running_account(reading, files, name, screens=None, now=None, workspace=None, repo=None, run=None):
    """A running Claude worker on one account (decision 58 part 6): move it to another account with
    room when its account is at its limit, else the home rule or decision 53's waiting rules. With its
    workspace, a move goes only to an account that trusts it (G87). Its `next_check` is one minute
    after the soonest reset of any account at its limit, so step j can wake on a worker account's
    reset as well as the home one."""
    now = now or datetime.now(timezone.utc)
    screens = screens or str(state_base() / SCREENS_DIR)
    table = account_table(reading, screens, now)
    res = running_account_answer(reading, files, name, table, workspace, repo, run)
    res["next_check"] = iso(accounts_next_check(table, now))
    return res


def running_account_answer(reading, files, name, table, workspace, repo=None, run=None):
    me = next((e for e in table if e["name"] == name), None)
    if me is None:
        return {"action": "go-on", "reason": "account %s is not in the profile, so nothing can be decided" % name,
                "rules": rules_hits(files), "plan": None}
    if me["plan"] is None:
        return {"action": "go-on", "reason": "%s; read it, then decide again" % me["why"], "rules": rules_hits(files),
                "plan": None, "need_read": [name]}
    plan = me["plan"]
    at_limit = plan["figure"] >= (FULL if me["role"] == "worker" else me["limit"])
    if not at_limit:
        if me["role"] == "home":
            return {"action": "go-on", "reason": "the home account is at %s%%, below its limit of %s%%"
                    % (fmt(plan["figure"]), fmt(me["limit"])), "rules": rules_hits(files), "plan": plan}
        action, reason, rules = decide_running(dict(reading, claude=plan), files)
        return {"action": action, "reason": "account %s: %s" % (name, reason), "rules": rules, "plan": plan}
    to, _ = choose(table, "worker", workspace=workspace, exclude=name, repo=repo, run=run)
    if to is not None:
        return {"action": "move", "to": to["name"], "to_config_dir": to["config_dir"], "rules": rules_hits(files),
                "plan": plan, "reason": ("account %s is at %s%%, its limit; account %s is %s: worker-stop with a resume "
                                         "note, then a fresh start there (decision 58 part 6)"
                                         % (name, fmt(plan["figure"]), to["name"], to["why"]))}
    if me["role"] == "home":
        ts = [w["resets_at"] for w in plan["windows"].values() if w["used_percent"] >= me["limit"] and w["resets_at"]]
        return {"action": "worker-stop", "rules": rules_hits(files), "plan": plan, "restart_at": max(ts) if ts else None,
                "reason": ("the home account is at %s%%, its limit of %s%%, and no other account has room: worker-stop "
                           "with a resume note, then restart with --retry-of after the reset, so the coordinator keeps "
                           "the last %d%% (decisions 58 part 6 and 60)" % (fmt(plan["figure"]), fmt(me["limit"]), FULL - me["limit"]))}
    action, reason, rules = decide_running(dict(reading, claude=plan), files)
    return {"action": action, "reason": "account %s, no other account has room: %s" % (name, reason), "rules": rules,
            "plan": plan}


def orca_call(args, timeout=None, executable="orca"):
    """(exit code, stdout) of one orca command, or (None, why) when it could not run."""
    try:
        p = subprocess.run([executable] + args, capture_output=True, text=True, timeout=timeout or ORCA_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired) as e:
        return None, "orca %s could not run (%s)" % (" ".join(args[:2]), type(e).__name__)
    return p.returncode, p.stdout


def launch_workspace(cmd_name, workspace):
    ws = os.path.abspath(workspace)
    if UNSAFE_PATH.search(ws) or "!" in ws or not os.path.isdir(ws):
        print("usage: %s: the workspace is not a folder, or holds a quote, $, backtick, backslash or !" % cmd_name,
              file=sys.stderr)
        return None
    return ws


def account_claude(cmd_name, name, workspace, title, claude_args):
    """The checked parts of one start on one account: (the workspace's full path, the claude start
    `CLAUDE_CONFIG_DIR='<its profile home>' claude <args>`), or None after printing why not."""
    def refuse(why):
        print("usage: %s: %s" % (cmd_name, why), file=sys.stderr)
        return None
    a = find_account(name)
    if a is None:
        return refuse("account %r is not in the profile" % name)
    cfg, problem = config_dir(a)
    if problem:
        return refuse(problem)
    ws = launch_workspace(cmd_name, workspace)
    if ws is None:
        return None
    if not START_TITLE_RE.fullmatch(title):
        return refuse("the title must be 1 to 80 plain characters")
    cmd = "claude " + claude_args
    if cfg:
        cmd = "CLAUDE_CONFIG_DIR='%s' %s" % (cfg, cmd)
    return ws, cmd


def close_fresh_shell(ws, handle, executable="orca"):
    """Only the original local handle captured just after creation with setup skipped.

    A preview can hide earlier work. Check the initial stream and then the
    rendered prompt for new input. Leave other shells and layouts alone.
    """
    if not handle or not re.fullmatch(r"term_[a-zA-Z0-9_-]{1,100}", handle):
        return

    def local(*args):
        rc, out = orca_call([*args, "--environment", "local", "--json"], timeout=5, executable=executable)
        reply = json.loads(out)
        if rc or reply["ok"] is not True:
            raise ValueError
        return reply["result"]

    action = "verify"
    try:
        selector = "path:" + ws
        tree = local("worktree", "show", "--worktree", selector)["worktree"]
        created = tree["createdAt"]
        if not (tree["path"] == ws and tree["hostId"] == "local" and tree["isMainWorktree"] is False
                and tree["cliProvenance"]["kind"] == "created-by-cli"
                and 0 <= time.time() * 1000 - created <= 120_000):
            return
        listing = local("terminal", "list", "--worktree", selector)
        if listing["truncated"] is not False or listing["totalCount"] != 1 or len(listing["terminals"]) != 1:
            return
        shell = listing["terminals"][0]
        name = Path(ws).name
        if not (shell["handle"] == handle and shell["worktreeId"] == tree["id"] and shell["worktreePath"] == ws
                and shell["branch"] == tree["branch"] and shell["executionHostId"] == "local"
                and shell["connected"] is True and shell["writable"] is True and shell["orphaned"] is False
                and shell["verdict"] == "live" and not shell.get("agentIdentity") and not shell.get("paneTitle")
                and 0 <= shell["lastOutputAt"] - created <= 5000 and shell["title"] == name
                and re.fullmatch(r"[\w.-]+@[\w.-]+ " + re.escape(name) + " %", shell["preview"])):
            return
        for source, flags in (("stream", []), ("screen", ["--screen"])):
            view = local("terminal", "read", "--terminal", handle, *flags)["terminal"]
            if not (view["handle"] == handle and view["status"] == "running" and view["source"] == source
                    and view["limited"] is False and view["truncated"] is False
                    and view["oldestCursor"] == view["latestCursor"] == "0" and view["tail"] == [shell["preview"]]):
                return
        # Orca has no conditional close. If the user switched to the workspace
        # or output changed during inspection, leave the shell in place.
        status = local("worktree", "ps")
        matches = [w for w in status["worktrees"] if w["worktreeId"] == tree["id"]]
        if status["truncated"] is not False or len(matches) != 1:
            return
        current = matches[0]
        if not (current["hostId"] == "local" and current["isActive"] is False and current["agents"] == []
                and current["createdAt"] == current["lastActivityAt"] == created
                and current["lastOutputAt"] == shell["lastOutputAt"] and current["liveTerminalCount"] == 1
                and current["unverifiableTerminalCount"] == 0):
            return
        action = "close"
        local("terminal", "close", "--terminal", handle)
    except (KeyError, TypeError, ValueError, OSError, OverflowError):
        print(f"Orca could not {action} the fresh shell. Continuing the worker start.", file=sys.stderr)


def account_terminal(cmd_name, name, workspace, title, claude_args, fresh_shell=None):
    """Open one terminal on one account, per session (decision 58 part 3): `orca terminal create`
    running `env -- CLAUDE_CONFIG_DIR='<its profile home>' claude <args>`, never `orca account select`.
    Why `env --` (session 184): when every word before `claude` is a NAME=value, Orca's terminal
    create puts ` --plugin-dir <its agent-view plugin>` straight after `claude` (lIa and JBe in
    Orca's packed app), so the kit's flags follow a path, and Claude Code 2.1.347 refuses that in
    a folder not yet trusted ("a file name may have added --model ... type it first"). With `env`
    in front, Orca adds nothing and still finds the account's CLAUDE_CONFIG_DIR after the `--`;
    Claude gets the same words the coordinator typed by hand on 14 Dec, which it accepted. The
    plugin only opens subagents from Orca's sidebar; no orchestration step uses it.
    Returns (exit code, Orca's answer)."""
    parts = account_claude(cmd_name, name, workspace, title, claude_args)
    if parts is None:
        return 1, ""
    ws, cmd = parts
    if fresh_shell and os.getenv("ORCA_ENVIRONMENT") in (None, "", "local") and not os.getenv("ORCA_PAIRING_CODE"):
        close_fresh_shell(ws, fresh_shell)
    return open_terminal(cmd_name, ws, title, "env -- " + cmd + " --dangerously-skip-permissions")


def open_terminal(cmd_name, ws, title, cmd):
    rc, out = orca_call(["terminal", "create", "--worktree", "path:%s" % ws, "--title", title, "--command", cmd, "--json"])
    if rc != 0:
        print("usage: %s: %s" % (cmd_name, out if rc is None else "orca terminal create failed (exit %d)" % rc),
              file=sys.stderr)
        return 1, ""
    return 0, out


def terminal_title(title):
    """The terminal's title for a start, made from the task's title (PR #119's B1): every run of
    characters outside START_TITLE_RE's set (quotes, $, backticks, newlines, '/', ',', anything not
    ASCII) becomes one space, spaces collapse, a leading '-' goes (so Orca never reads the title as
    a flag), and it is cut to 80. The task's real title still goes to task-create. Returns None when
    nothing is left, or the title is over START_TITLE_RAW_MAX."""
    if not isinstance(title, str) or len(title) > START_TITLE_RAW_MAX:
        return None
    clean = " ".join(START_TITLE_OUT.sub(" ", title).split()).lstrip("- ")[:80].strip()
    return clean if START_TITLE_RE.fullmatch(clean) else None


def start_effort(files, fix_round, raise_why, asked):
    """Decision 56's effort for a worker or fix-round start: medium, raised to high only for a
    rules task (rules_hits, the same list decide-start uses), a fix round blocked twice, or a
    reason the round gives (security-sensitive code). files is None when no list was given.
    Returns (effort, why) or (None, refusal)."""
    if asked not in START_EFFORTS:
        return None, "effort must be medium or high"
    if fix_round < 0:
        return None, "--fix-round must be 0 or more"
    if raise_why is not None and not re.fullmatch(r"[A-Za-z0-9 ,.:;()/_-]{1,120}", raise_why):
        return None, "--raise-why must be 1 to 120 plain characters"
    reasons = []
    if files is not None:
        hits = rules_hits(files)
        if hits:
            reasons.append("a rules task (%s)" % ", ".join(hits[:3]))
    if fix_round >= START_RAISE_FIX_ROUND:
        reasons.append("fix round %d, so this task's fix rounds have been blocked twice" % fix_round)
    if raise_why:
        reasons.append(raise_why)
    if asked == "high" and not reasons:
        return None, "--effort high needs a reason from decision 56's raise rule: --raise-why, a rules file list or --fix-round %d" % START_RAISE_FIX_ROUND
    if reasons:
        return "high", "raised by decision 56: " + "; ".join(reasons)
    return "medium", "decision 56's default" + ("" if files is not None else " (no file list given, so no rules check)")


def start_effort_line(title, effort, why):
    return "effort %s for %s: %s" % (effort, title, why)


RUN_ID_RE = re.compile(r"run_[A-Za-z0-9_]{1,80}")   # the guard's handover reads run_[A-Za-z0-9_]+
COORDINATOR_TITLE = "coordinator"   # the successor checks its tab carries this title (KIT-225)


def codex_app_server(binary, workspace, home, *calls):
    """Run configuration RPCs without starting a model session."""
    env = dict(os.environ, CODEX_HOME=home) if home else os.environ
    requests = [
        {"id": 0, "method": "initialize", "params": {
            "clientInfo": {"name": "zeroe-guard", "version": "1"}, "capabilities": {"experimentalApi": True}}},
        {"method": "initialized"},
    ]
    requests.extend(dict(call, id=i) for i, call in enumerate(calls, 1))
    with subprocess.Popen([binary, "app-server"], cwd=workspace, env=env, stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as process:
        try:
            # The server stops on stdin EOF. Keep it open until all replies arrive.
            process.stdin.write(b"".join(json.dumps(request).encode() + b"\n" for request in requests))
            process.stdin.flush()
            replies, pending = {}, b""
            deadline = time.monotonic() + 5
            with selectors.DefaultSelector() as ready:
                ready.register(process.stdout, selectors.EVENT_READ)
                while time.monotonic() < deadline and ready.select(max(0, deadline - time.monotonic())):
                    chunk = os.read(process.stdout.fileno(), 65536)
                    if not chunk or len(pending) + len(chunk) > 1024 * 1024:
                        break
                    *lines, pending = (pending + chunk).split(b"\n")
                    for line in lines:
                        entry = json.loads(line)
                        ident = entry.get("id")
                        if type(ident) is int and 1 <= ident <= len(calls):
                            if "result" not in entry:
                                raise ValueError("Codex refused %s" % calls[ident - 1]["method"])
                            replies[ident] = entry["result"]
                    if len(replies) == len(calls):
                        return [replies[i] for i in range(1, len(calls) + 1)]
        finally:
            process.kill()
    raise ValueError("Codex did not return its configuration replies")


def codex_start(name, workspace):
    ws = launch_workspace("start-terminal", workspace)
    if ws is None:
        return None
    if name is not None:
        print("usage: start-terminal: omit --account for Codex because Orca supplies its active Codex account",
              file=sys.stderr)
        return None
    binary = codex_paths(runtime_override=False)["binary"]
    if binary is None:
        print("usage: start-terminal:", CODEX_RUNTIME_REQUIRED, file=sys.stderr)
        return None
    start = "'%s' --dangerously-bypass-approvals-and-sandbox" % binary
    try:
        role = json.loads(MODELS_FILE.read_text(encoding="utf-8")).get("codex_coordinator")
    except (OSError, ValueError, AttributeError):
        role = None
    model, effort = (role.get("model"), role.get("effort")) if isinstance(role, dict) else (None, None)
    if (not isinstance(model, str) or not CODEX_MODEL.fullmatch(model)
            or effort not in ("low", "medium", "high", "xhigh")):
        print("usage: start-terminal: %s must give codex_coordinator a plain model and supported effort"
              % MODELS_FILE, file=sys.stderr)
        return None
    return ws, "%s -m %s -c model_reasoning_effort=%s" % (start, model, effort)


def coordinator_start_line(name, workspace, title, model, bind, note, agent):
    """The coordinator's handover command (decision 100, KIT-225), as one line to copy out in full:
    `orca terminal create --worktree "path:<main checkout>" --title coordinator --json --command
    "orca orchestration run-use --id <run> && <the agent start> '<first prompt>'"`. It runs nothing:
    the coordinator types the printed line itself, so the guard reads the whole command, bind
    included (handover_split and restart_claude_start). None after printing why, for a run id, note
    path or kit folder the guard's handover would refuse."""
    def refuse(why):
        print("usage: start-terminal: %s" % why, file=sys.stderr)
        return None
    if not RUN_ID_RE.fullmatch(bind or ""):
        return refuse("--coordinator needs --bind <run id>, a run_ id of letters, digits and _")
    if title != COORDINATOR_TITLE:
        return refuse("--coordinator's tab is titled %s, so the successor can check it" % COORDINATOR_TITLE)
    if not note or not os.path.isabs(note) or UNSAFE_PATH.search(note) or re.search(r"[!\"#&;|<>(){}*?\[\]^~]", note):
        return refuse("--coordinator needs --note <the note's full path>, with no quote, $, backtick, "
                      "backslash, ! or other shell sign in it")
    if agent == "codex":
        parts = codex_start(name, workspace)
    else:
        kit = str(state_base())
        if UNSAFE_PATH.search(kit) or re.search(r"\s|[!#&;|<>(){}*?\[\]^~]", kit):
            return refuse("the kit folder %s holds a space or a shell sign, so the settings path cannot go "
                          "unquoted into the start" % kit)
        parts = account_claude("start-terminal", name, workspace, title,
                               "--model %s --effort %s --autocompact %s --dangerously-skip-permissions --settings %s"
                               % (model, COORDINATOR_EFFORT, COORDINATOR_AUTOCOMPACT,
                                  os.path.join(kit, "coordinator-settings.json")))
    if parts is None:
        return None
    ws, start = parts
    prompt = ("You are the coordinator of run %s. Pick up the handoff note %s with the handoff skill, "
              "mode coordinator restart." % (bind, note))
    local = " --environment local" if agent == "codex" else ""
    return ('orca terminal create --worktree "path:%s" --title %s%s --json --command '
            '"orca orchestration run-use --id %s%s && %s \'%s\'"'
            % (ws, COORDINATOR_TITLE, local, bind, local, start, prompt))


def start_terminal(name, workspace, title, effort, model, files=None, fix_round=0, raise_why=None,
                   coordinator=False, bind=None, note=None, agent="claude", fresh_shell=None):
    """The worker's terminal on the picked account. Prints Orca's answer; the round passes its
    handle to `orca orchestration worker-start --terminal`. The effort is decision 56's
    (start_effort), and its one line goes to stderr for the round log. With one account in the
    profile the account may be left out. effort None means medium for a worker.
    With coordinator=True it opens nothing (KIT-225): it prints the coordinator's handover command
    for the coordinator to type out in full (coordinator_start_line): effort high, `--autocompact
    500k`, bypass with the coordinator's settings file, and no `--strict-mcp-config`, so a
    coordinator on the home account keeps its connectors; the worker raise options are refused with
    it, and --bind and --note are refused without it. model None means the models file's worker
    (or, with coordinator=True, coordinator) role. Returns the exit code."""
    if agent == "codex":
        if not coordinator:
            print('usage: start Codex workers with orca orchestration worker-start --worktree "path:<workspace>" --agent codex',
                  file=sys.stderr)
            return 1
        if effort is not None or model is not None:
            print("usage: start-terminal: the Codex coordinator uses its configured model and effort", file=sys.stderr)
            return 1
    elif model is None:
        model = model_for("coordinator" if coordinator else "worker", "start-terminal")
        if model is None:
            return 1
    if agent == "claude" and not re.fullmatch(r"claude-[a-z0-9-]{1,40}", model):
        print("usage: start-terminal: the model must be a claude-* name", file=sys.stderr)
        return 1
    if not coordinator and (bind is not None or note is not None):
        print("usage: start-terminal: --bind and --note are for --coordinator only", file=sys.stderr)
        return 1
    if coordinator:
        if effort not in (None, COORDINATOR_EFFORT):
            print("usage: start-terminal: the coordinator runs at effort high (decision 56)", file=sys.stderr)
            return 1
        if files is not None or fix_round or raise_why is not None:
            print("usage: start-terminal: --files, --fix-round and --raise-why are for worker starts, "
                  "not --coordinator", file=sys.stderr)
            return 1
    if name is None and agent == "claude":
        accts = accounts()
        if len(accts) != 1:
            print("usage: start-terminal: --account is needed when the profile has more than one account", file=sys.stderr)
            return 1
        name = accts[0]["name"]
    clean = terminal_title(title)
    if clean is None:
        print("usage: start-terminal: the title has no letter, digit or plain character left once cleaned, "
              "or is over %d characters" % START_TITLE_RAW_MAX, file=sys.stderr)
        return 1
    title = clean
    if coordinator:
        line = coordinator_start_line(name, workspace, title, model, bind, note, agent)
        if line is None:
            return 1
        print(line)
        return 0
    effort, why = start_effort(files, fix_round, raise_why, effort or "medium")
    if effort is None:
        print("usage: start-terminal: %s" % why, file=sys.stderr)
        return 1
    rc, out = account_terminal("start-terminal", name, workspace, title, "--model %s --effort %s --autocompact %s "
                               "--strict-mcp-config" % (model, effort, START_AUTOCOMPACT),
                               fresh_shell=None if fix_round else fresh_shell)
    if rc == 0:
        print(start_effort_line(title, effort, why), file=sys.stderr)
    sys.stdout.write(out)
    return rc


SCREEN_WAIT_MS = 30000
# Only the owner answers startup questions (G87, decision 117).
TRUST_PROMPT = re.compile(r"trust\s+(the\s+files\s+in\s+)?this\s+folder|do\s+you\s+trust|hooks need review", re.I)


def screen_text(handle):
    """The terminal's rendered screen as text, or None when it could not be read."""
    rc, out = orca_call(["terminal", "read", "--terminal", handle, "--screen", "--json"])
    if rc != 0:
        return None
    try:
        tail = json.loads(out)["result"]["terminal"]["tail"]
    except (ValueError, KeyError, TypeError):
        return None
    if not isinstance(tail, list):
        return None
    return "\n".join(str(x) for x in tail)[:SCREEN_MAX_BYTES]


def read_screen(name, workspace, screens):
    """Read one account's /usage screen and save it for `pick` (G76): a short Claude Code session on
    the account, in a workspace the account has trusted, sends /usage (a local command: no model
    call), reads the rendered screen, then closes the terminal. It refuses, opening no terminal,
    unless the account's .claude.json shows the workspace trusted, and it reads the screen before
    typing. Leave a trust or hook question open for the owner and send no keys. Saves `<screens>/<name>.txt` only when the screen
    parses. Prints a JSON answer. Exit 0 saved, 1 not."""
    now = datetime.now(timezone.utc)
    a = find_account(name)
    if a is not None:
        cfg, problem = config_dir(a)
        # No `repo` on purpose: read-screen's workspace already exists, so git alone names its repo.
        if not problem and trust_check(cfg, workspace) is not True:
            target = main_checkout(workspace)[0] or os.path.abspath(workspace)
            print("usage: read-screen: account %s has not trusted %s or its trust could not be read. "
                  "No terminal opened. Only the owner can grant trust. %s"
                  % (name, clean(target, REASON_MAX), TRUST_CHOICE), file=sys.stderr)
            return 1
    rc, out = account_terminal("read-screen", name, workspace, "usage %s" % slug(name), "--strict-mcp-config")
    if rc != 0:
        return 1
    try:
        handle = json.loads(out)["result"]["terminal"]["handle"]
    except (ValueError, KeyError, TypeError):
        handle = None
    if not isinstance(handle, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,120}", handle):
        print("usage: read-screen: Orca's answer gave no terminal handle", file=sys.stderr)
        return 1
    why, text = "", None
    waiting = False
    try:
        orca_call(["terminal", "wait", "--terminal", handle, "--for", "tui-idle", "--timeout-ms", str(SCREEN_WAIT_MS), "--json"],
                  timeout=SCREEN_WAIT_MS // 1000 + 15)
        first = screen_text(handle)
        if first is None:
            why = "the terminal's first screen could not be read, so nothing was typed into it"
        elif TRUST_PROMPT.search(ANSI.sub("", first)):
            waiting = True
            why = "folder trust or hook review awaits the owner in the usage tab, nothing was typed"
        else:
            rc, _ = orca_call(["terminal", "send", "--terminal", handle, "--text", "/usage", "--enter", "--json"])
            if rc != 0:
                why = "could not send /usage to the terminal"
            else:
                orca_call(["terminal", "wait", "--terminal", handle, "--for", "tui-idle", "--timeout-ms",
                           str(SCREEN_WAIT_MS), "--json"], timeout=SCREEN_WAIT_MS // 1000 + 15)
                text = screen_text(handle)
                if text is None:
                    why = "the terminal's screen could not be read"
    finally:
        if not waiting:
            orca_call(["terminal", "close", "--terminal", handle, "--json"])
    plan = parse_screen(text, now, now) if text else None
    res = {"account": name, "saved": False, "terminal": handle}
    if plan is None:
        res["why"] = why or ("the screen does not show both the session and the weekly (all models) figure, each at "
                             "100% or less (a sign-in screen, or cut off?)")
    else:
        folder = Path(screens)
        folder.mkdir(mode=0o700, parents=True, exist_ok=True)
        target = folder / ("%s.txt" % name)
        if target.is_symlink():
            res["why"] = "the saved screen's path is a symlink; not written"
        else:
            tmp = folder / (".%s.tmp" % slug(name))
            tmp.write_text(text, encoding="utf-8")
            os.replace(tmp, target)
            res.update(saved=True, path=str(target), figure=plan["figure"])
    print(json.dumps(res, indent=2))
    return 0 if res["saved"] else 1


# ---------------------------------------------------------------- output

def next_check(reading, now=None):
    """(time, windows): one minute after the soonest future reset among the plans' windows that hold
    work back, so the next round resumes held starts and held reviews; (None, []) when none does.
    A window holds work back from START_LIMIT (the bands), and the 5-hour window from the pace
    threshold (the pace cap, the profile's limits.paceFrom). A stale window has reset already and
    holds nothing."""
    now = now or datetime.now(timezone.utc)
    holding = []
    for key, w in sorted((reading["claude"] or {}).get("windows", {}).items()):
        limit = min(pace_from_setting(), START_LIMIT) if key == "session" else START_LIMIT
        if w["used_percent"] >= limit and w["resets_at"] and w["resets_at"] > now:
            holding.append((w["resets_at"], key))
    for key, w in (reading["codex"] or {}).get("windows", {}).items():
        if not w["stale"] and w["used_percent"] >= START_LIMIT and w["resets_at"] and w["resets_at"] > now:
            holding.append((w["resets_at"], "codex:" + key))
    if not holding:
        return None, []
    soonest = min(t for t, _ in holding)
    return soonest + timedelta(seconds=NEXT_CHECK_AFTER), [k for t, k in holding if t == soonest]


def summary_line(reading):
    def one(name, p):
        if p is None:
            return "%s: no reading" % name
        stale_note = " (stale reading past reset)" if name == "Claude" else " (stale observation)"
        parts = ", ".join("%s %s%%%s" % (k, fmt(w["used_percent"]), stale_note if w["stale"] else "")
                          for k, w in sorted(p["windows"].items()))
        reset = ", resets %s" % iso(p["soonest_reset"]) if p["soonest_reset"] else ""
        ex = p["extra_usage"]
        extra = ex["state"]
        if ex["state"] == "room":
            extra += " (%s)" % spent_text(ex)
        if ex["reserve"] is not None:
            extra += ", credits %s" % ("usable" if ex["credits_usable"] else "not usable")
        elif ex.get("no_reserve"):
            extra += ", no credits (no credit reserve in the profile)"
        else:
            extra += ", never credits"
        return "%s %s%% (%s; %s%s; extra usage %s)" % (name, fmt(p["figure"]), p["band"], parts, reset, extra)
    ctl = "proved" if reading["codex_control"]["proved"] else "not proved"
    return "%s. %s. Codex control %s." % (one("Claude", reading["claude"]), one("Codex", reading["codex"]), ctl)


def reading_json(reading):
    nxt, holding = next_check(reading)
    return {"ok": True, "next_check": iso(nxt), "next_check_windows": holding, "claude": plan_json(reading["claude"]), "codex": plan_json(reading["codex"]),
            "codex_control": reading["codex_control"], "soonest_reset": iso(reading["soonest_reset"]),
            "extra_usage": {"claude": reading["claude"]["extra_usage"] if reading["claude"] else None,
                            "codex": reading["codex"]["extra_usage"] if reading["codex"] else None},
            "credits": {"claude": {"usable": bool(reading["claude"] and reading["claude"]["extra_usage"]["credits_usable"]),
                                   "reserve": credit_reserve()},
                        "codex": {"usable": False}},
            "profile": profile_json(),
            "line": summary_line(reading)}


def run_state(run):
    """(the run's state as a dict, None) or (None, why it cannot be read)."""
    if not RUN_ID_RE.match(run) or not run.strip("."):   # no "." or ".." as a run
        return None, "the run id %r is not a valid run id" % run
    path = state_base() / "coordinator" / run / "state.json"
    try:
        if path.is_symlink():
            return None, "the run's state.json is a symlink"
        if not path.is_file():
            return None, "the run's state.json is missing"
        if path.stat().st_size > 1_000_000:
            return None, "the run's state.json is over 1 MB"
        st = json.loads(path.read_text(encoding="utf-8"))
    except Exception as e:   # any state that cannot be read: an error, never a crash
        return None, "the run's state.json cannot be read (%s)" % type(e).__name__
    if not isinstance(st, dict):
        return None, "the run's state.json is not a JSON object"
    return st, None


def run_record(run):
    """The run's state, read once: run_state's (state, error) pair, or None when no run is given.
    run_repo and run_workspaces_folders both take it, so the state is not read twice (KIT-312)."""
    return run_state(run) if run else None


def run_repo(record):
    """The repo's main checkout the run records (`repo_path`, from round-state.py init
    --repo-path), or None: where a workspace not made yet takes its trust from (KIT-252).
    `record` is run_record's answer."""
    if not record:
        return None
    rp = (record[0] or {}).get("repo_path")
    return rp if isinstance(rp, str) and os.path.isabs(rp) else None


def run_workers(run):
    """(workers running, max_workers, error) from the run's state: the workers that are building,
    by round-state.py's own counts_against_cap rule (one home for what counts against max_workers;
    since KIT-59 a done worker whose pull request is in review does not), and
    settings.max_workers. (None, None, None) when no run is given: the pace cap is then not
    applied. When a run is given but its state cannot be read, error says why, and decide-start
    holds a new worker (fails closed), unless --running stands in for the state."""
    if not run:
        return None, None, None
    st, error = run_state(run)
    if error:
        return None, None, error
    try:
        live = state_helper().counts_against_cap
        running = sum(1 for w in (st.get("workers") or {}).values() if isinstance(w, dict) and live(st, w))
        mw = (st.get("settings") or {}).get("max_workers")
    except Exception as e:   # any state that cannot be read: an error, never a crash
        return None, None, "the run's state.json cannot be read (%s)" % type(e).__name__
    mw = mw if isinstance(mw, int) and not isinstance(mw, bool) and mw >= 1 else None
    return running, mw, None


def emit(obj):
    print(json.dumps(obj, indent=2, sort_keys=True))


def failed(cmd, error, detail=None):
    items, settle = needs_you(error=error)
    out = {"ok": False, "error": error, "needs_you": items, "settle": settle,
           "line": "Usage could not be read: %s" % error}
    if cmd in ("decide-start", "pick"):
        out.update(action="hold", reason="nothing starts: the usage could not be read (%s)" % error)
    elif cmd == "decide-running":
        out.update(action="go-on", reason="no reading, so nothing can be decided: %s" % error)
    emit(out)
    said = " (orca said: %s)" % detail if detail else ""
    print("usage: %s%s" % (out.get("reason") or out["line"], said), file=sys.stderr)
    return 3


def main(argv=None):
    ap = argparse.ArgumentParser(description="Decision 53's usage bands, for the loop.")
    sub = ap.add_subparsers(dest="cmd")
    sub.required = True
    for name in ("read", "decide-start", "decide-running", "pick"):
        p = sub.add_parser(name)
        p.add_argument("--from", dest="from_file", help="a stand-in answer of orca account list --json")
        p.add_argument("--run", help="the run id, to read its Codex control")
        if name in ("pick", "decide-running"):
            p.add_argument("--screens", help="the folder of saved /usage screens (default <state base>/%s)" % SCREENS_DIR)
            p.add_argument("--now", help="for tests only: the time now, ISO")
        if name == "pick":
            p.add_argument("--agent", choices=("claude", "codex"), help="limit worker picks to this tool")
            p.add_argument("--kind", choices=tuple(EXPECTED_USE), required=True)
            p.add_argument("--workspace", help="the start's workspace, for the trust check (G87)")
            p.add_argument("--running", type=int, help="for tests only: workers running now")
            p.add_argument("--max-workers", type=int, help="for tests only: the run's max_workers")
        if name == "decide-running":
            p.add_argument("--account", help="the account the worker runs on (several accounts, decision 58 part 6)")
            p.add_argument("--workspace", help="the worker's workspace, so a move goes only to an account that trusts it (G87)")
        if name == "decide-start":
            p.add_argument("--kind", choices=["worker", "review"], required=True)
            p.add_argument("--running", type=int,
                           help="for tests only: workers running now; overrides the run's state")
            p.add_argument("--max-workers", type=int,
                           help="for tests only: the run's max_workers; overrides the run's state")
        if name != "read":
            p.add_argument("--files", default="", help="the task's file list, comma-separated")
        if name == "decide-running":
            p.add_argument("--agent", choices=["claude", "codex"], default="claude",
                           help="the running worker's agent (default claude)")
    for name in ("codex-refused", "codex-secrets"):
        sub.add_parser(name).add_argument("workspace", help="the Codex worker's workspace")
    sub.add_parser("codex-paths")
    sub.add_parser("codex-report").add_argument("file", help="the worker's final message, as data")
    p = sub.add_parser("account-home")
    p.add_argument("account", help="an account name from the profile")
    for name in ("start-terminal", "start-effort"):
        p = sub.add_parser(name)
        p.add_argument("--files", default=None, help="the task's file list, comma-separated: a rules task starts at high")
        p.add_argument("--fix-round", type=int, default=0, help="the fix round this start is (0 for a first build)")
        p.add_argument("--raise-why", default=None, help="another raise reason of decision 56, such as security-sensitive code")
        p.add_argument("--effort", default=None if name == "start-terminal" else "medium",
                       help="medium (default); high only with a raise reason, or with --coordinator")
        p.add_argument("--title", required=(name == "start-terminal"), default="the task")
        if name == "start-terminal":
            p.add_argument("--account", default=None, help="may be left out when the profile has one account")
            p.add_argument("--workspace", required=True)
            p.add_argument("--fresh-shell", help="initial handle from a new local workspace with setup skipped")
            p.add_argument("--model", default=None, help="default: the models file's worker role, or coordinator with --coordinator")
            p.add_argument("--coordinator", action="store_true",
                           help="print the coordinator's handover command, to type out in full; opens nothing")
            p.add_argument("--agent", choices=("claude", "codex"), default="claude",
                           help="start Claude (default) or print a Codex coordinator command")
            p.add_argument("--bind", default=None, help="with --coordinator: the run id the new tab binds to")
            p.add_argument("--note", default=None, help="with --coordinator: the handoff note's full path")
    p = sub.add_parser("read-screen")
    p.add_argument("--account", required=True)
    p.add_argument("--workspace", required=True, help="a workspace the account has trusted")
    p.add_argument("--screens", help="the folder of saved /usage screens (default <state base>/%s)" % SCREENS_DIR)
    a = ap.parse_args(argv)
    if a.cmd == "account-home":
        acct = find_account(a.account)
        if acct is None:
            print("usage: account-home: account %r is not in the profile" % a.account, file=sys.stderr)
            return 2
        cfg, problem = config_dir(acct)
        if problem:
            print("usage: account-home: %s" % problem, file=sys.stderr)
            return 1
        if cfg:
            print(cfg)
        return 0
    if a.cmd == "start-terminal":
        files = None if a.files is None else split_files(a.files)
        return start_terminal(a.account, a.workspace, a.title, a.effort, a.model, files, a.fix_round, a.raise_why,
                              a.coordinator, a.bind, a.note, a.agent, a.fresh_shell)
    if a.cmd == "start-effort":
        title = terminal_title(a.title)
        if title is None:
            print("usage: start-effort: the title has no letter, digit or plain character left once cleaned, "
                  "or is over %d characters" % START_TITLE_RAW_MAX, file=sys.stderr)
            return 1
        files = None if a.files is None else split_files(a.files)
        effort, why = start_effort(files, a.fix_round, a.raise_why, a.effort)
        if effort is None:
            print("usage: start-effort: %s" % why, file=sys.stderr)
            return 1
        model = model_for("worker", "start-effort")
        if model is None:
            return 1
        print(json.dumps({"effort": effort, "model": model, "reason": why,
                          "line": start_effort_line(title, effort, why)}))
        return 0
    if a.cmd == "read-screen":
        return read_screen(a.account, a.workspace, a.screens or str(state_base() / SCREENS_DIR))
    now = None
    if getattr(a, "now", None):
        now = parse_time(a.now)
        if now is None:
            print("usage: --now must be an ISO time", file=sys.stderr)
            return 2
    if a.cmd == "codex-report":
        return cmd_codex_report(a.file)
    if a.cmd == "codex-refused":
        return cmd_codex_refused(a.workspace)
    if a.cmd == "codex-secrets":
        return cmd_codex_secrets(a.workspace)
    if a.cmd == "codex-paths":
        paths = codex_paths()
        if not paths["binary"]:
            print(CODEX_RUNTIME_REQUIRED, file=sys.stderr)
        emit(paths)
        return 0
    try:
        reading = read_usage(a.from_file, a.run, allow_codex_only=a.cmd == "read" or (
            a.cmd == "pick" and a.kind == "worker") or (
            a.cmd == "decide-running" and a.agent == "codex"), now=now)
    except ReadFailed as e:
        return failed(a.cmd, str(e), getattr(e, "detail", None))
    out = reading_json(reading)
    items, settle = needs_you(reading)
    out.update(needs_you=items, settle=settle)
    if a.cmd == "read":
        emit(out)
        return 0
    files = split_files(a.files)
    if a.cmd == "pick":
        running, mw, state_error = run_workers(a.run)
        if a.running is not None:
            running = max(0, a.running)
        if a.max_workers is not None and a.max_workers >= 1:
            mw = a.max_workers
        record = run_record(a.run)
        res = pick(reading, a.kind, files, a.workspace, a.screens, now, running, mw, state_error,
                   repo=run_repo(record), run=record, live=a.from_file is None, agent=a.agent)
        rules = res.pop("rules") or []
        if res["action"] == "start-codex":
            for item in out["needs_you"]:
                if item["id"].startswith("usage:claude-credits-reserve:"):
                    item.update(blocking=False, title=credits_note(reading["claude"]["extra_usage"]) + ". Claude starts are held.")
        res["needs_you"] = out["needs_you"] + res.pop("items")
        out.update(res, rules_task=bool(rules), rules_files=rules)
        emit(out)
        if out["action"] == "read-first":
            print("usage: read-first: %s" % out["reason"], file=sys.stderr)
            return 5
        if out["action"] == "hold":
            print("usage: hold: %s" % out["reason"], file=sys.stderr)
            return 4
        return 0
    if a.cmd == "decide-running" and a.agent == "claude" and a.account and len(accounts()) > 1:
        record = run_record(a.run)
        res = decide_running_account(reading, files, a.account, a.screens, now, a.workspace, run_repo(record), record)
        plan, rules = res.pop("plan"), res.pop("rules")
        at = res.pop("restart_at", None) or (restart_after(plan) if plan else None)
        out.update(res, agent="claude", account=a.account, rules_task=bool(rules), rules_files=rules,
                   restart_after=iso(at) if res["action"] == "worker-stop" else None)
        emit(out)
        return 0
    if a.cmd == "decide-start":
        running, mw, state_error = run_workers(a.run)
        if a.running is not None:
            running = max(0, a.running)
        if a.max_workers is not None and a.max_workers >= 1:
            mw = a.max_workers
        action, reason, rules = decide_start(reading, a.kind, files, running, mw, state_error=state_error)
        cap, _ = pace_cap(reading, mw or default_max_workers())
        out.update(action=action, reason=reason, kind=a.kind, rules_task=bool(rules), rules_files=rules,
                   pace={"running": running, "max_workers": mw or default_max_workers(), "cap": cap,
                         "from": pace_from_setting(), "state_error": state_error if running is None else None,
                         "applied": a.kind == "worker" and ((running is not None and cap is not None)
                                                            or (running is None and bool(state_error)))})
        emit(out)
        if action == "hold":
            print("usage: hold: %s" % reason, file=sys.stderr)
            return 4
        return 0
    if a.agent == "codex":
        home, _ = picked_codex_home(run_record(a.run), live=a.from_file is None) if a.account else (None, None)
        if a.account and (home is None or a.account != home.parent.name):
            action, reason = "go-on", "Orca's Codex usage cannot be matched to the running worker's account"
        else:
            action, reason = decide_running_codex(reading)
        if a.account:
            out["account"] = a.account
        rules, plan = rules_hits(files), reading["codex"]
    else:
        action, reason, rules = decide_running(reading, files)
        plan = reading["claude"]
    out.update(action=action, reason=reason, agent=a.agent, rules_task=bool(rules), rules_files=rules,
               restart_after=iso(restart_after(plan)) if action == "worker-stop" else None)
    if action == "worker-stop" and out["restart_after"] is None:
        out["reason"] += ("; the reset time could not be read, so restart once a later reading is below %d%%"
                          % FULL)
    emit(out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
