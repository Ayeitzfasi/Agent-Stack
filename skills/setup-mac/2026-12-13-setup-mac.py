#!/usr/bin/env python3
"""The steps of /setup-mac, as data, and a runner for them (plan task "Write the bootstrap script").

The agent drives it: a dry run to see where the Mac stands, then one step's fix at a time, then
the step's check again. It never runs `sudo`, never signs in and never changes a macOS setting:
those steps are the person's, and it says exactly what they do.

Usage (Python standard library only, run it with python3 -I):
  2026-12-13-setup-mac.py [--dry-run] [--starter] [--json] [--recheck] [--repo <folder>]
        The default. Checks only and changes nothing, not even the progress file. Prints each
        step as done, declined, to do, person or blocked. Exit 0 when ready, 1 when something
        is left, 3 when a step is blocked (stop and report).
  2026-12-13-setup-mac.py --apply <step id> [--repo <folder>]
        Runs that one step's fix, then its check, and records the result. A person step or a
        sudo step is never run: it prints what the person does. Exit 0 done, 1 not yet,
        3 stopped (failed twice, or IT blocked it).
  2026-12-13-setup-mac.py --mark <step id>
        Records the person's "done" for a step no command can read honestly (Login Items, the
        phone, automatic updates, the hook listing). Exit 0.
  2026-12-13-setup-mac.py --decline <step id>
        Record the owner's no for an optional Mac preference until --reset.
  2026-12-13-setup-mac.py --reset <step id>
        Forgets what the progress file holds for that step, after the person fixed a blocker.
  2026-12-13-setup-mac.py --list [--json]
        The steps as data: id, what it checks, the check command, the fix, whether it needs sudo.
Exit 2 on a usage error or an unsafe progress path.

The progress file is ${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/setup-mac/progress.json, outside every
repo, in a folder private to this user (mode 700). A dry run reads it and never writes it.
"""

import glob
import fcntl
import hashlib
import importlib.util
import json
import os
import plistlib
import re
import runpy
import secrets
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
import time
from contextlib import ExitStack, contextmanager
from pathlib import Path

HERE = Path(__file__).resolve().parent
KIT = HERE.parent.parent
MAC_CHECK = KIT / "skills" / "zeroe-start" / "2026-12-12-mac-check.py"
USAGE_PY = KIT / "skills" / "coordinate" / "2026-12-08-usage.py"
HOOK_CHECK = KIT / "hooks" / "2026-12-06-hook-check.sh"
GSTACK_TAG = "v1.107.0.0"
# The commit that tag named when gstack was pinned (plan, "Install gstack, pinned"; decisions log).
# The clone's HEAD must equal this full commit exactly, not just start with it (KIT-506, KIT-526).
# Messages print the short form for reading; the check always uses the full hash.
GSTACK_COMMIT = "3acc02fe3f55a3af0ce6a07043e43709f893f4aa"
GSTACK_COMMIT_SHORT = GSTACK_COMMIT[:7]
GSTACK_URL = "https://github.com/garrytan/gstack.git"
CHECK_TIMEOUT = 90
FIX_TIMEOUT = 1800
CONTROL = re.compile(r"[\x00-\x1f\x7f]")
# What an install says when IT (a device-management profile) blocks it. Never worked around.
IT_BLOCK = re.compile(r"operation not permitted|not allowed by (your|the) administrator|"
                      r"managed by your organi[sz]ation|blocked by (your|the) (administrator|organi[sz]ation)|"
                      r"\bMDM\b|mobile device management", re.I)
STAGES = {
    "start": "Stop 1, at the start: sign-ins and the first installs only you can click through",
    "tools": "Tools the agent installs and sets",
    "macos": "Stop 2, macOS prompts and settings",
}

# ---------- the steps, as data
#
# id        the step's name, for --apply, --mark and --reset
# stage     start, tools or macos (see STAGES): person steps are gathered into a stop per stage
# title     the Step column
# checks    what it checks, in plain words
# check     how: {"maccheck": row}, {"cmd": argv, "expect": regex}, {"cmd": argv, "parse": name},
#           {"file": path, "expect": regex}, {"exists": path}, {"glob": [patterns]} (any one matches),
#           {"private_dir": path}, {"telemetry": True} (telemetry_parts) or {"none": why}; a "head":
#           folder key first checks that the git checkout there is at GSTACK_COMMIT
# fix       a list of commands ({"argv", "cwd", "optional"}) or {"head": folder} (stop unless that
#           checkout is at GSTACK_COMMIT), {"telemetry": True} (telemetry_fix), or "person"
# done_note a line printed after the step's fix has run and its check passes
# person    what the person does, word for word, when the fix is "person" or the step needs sudo
# why       what the agent does and why, for the "What I'll do and why" column
# sudo      the fix needs the Mac password: the script prints it for the person, never runs it
# needs     steps that must be done first
# always    checked on every run, even when the progress file holds it as done
# markable  the person may record it done with --mark (no command can read it honestly)
# skip      {"repo": True} or {"file", "expect", "reason"}: the step does not apply here
#
# Paths and arguments may hold {home}, {claude_dir}, {state}, {kit}, {repo} and {gstack}.

STEPS = [
    {"id": "agent", "stage": "start", "title": "Codex or Claude Code",
     "checks": "at least one tool is installed", "check": {"maccheck": "Agent"},
     "fix": "person", "why": "The kit runs in either tool."},
    {"id": "codex", "stage": "start", "title": "Codex",
     "checks": "the codex command runs", "check": {"maccheck": "Codex"},
     "fix": "person", "why": "Codex runs the kit."},
    {"id": "codex-signin", "stage": "start", "title": "Codex sign-in", "needs": ["codex"],
     "checks": "Codex is signed in", "check": {"cmd": ["codex", "login", "status"],
     "expect": r"(?i)logged in", "ok": "signed in", "bad": "not signed in"},
     "fix": "person", "person": "Run `codex login` and complete sign-in.",
     "why": "Codex needs a sign-in to run tasks."},
    {"id": "codex-kit", "stage": "start", "title": "Codex kit",
     "checks": "the plugin is installed and enabled", "check": {"maccheck": "Codex kit"},
     "fix": "person", "why": "Codex loads the kit's skills."},
    {"id": "claude-code", "stage": "start", "title": "Claude Code",
     "checks": "the claude command runs", "check": {"maccheck": "Claude Code"}, "fix": "person",
     "why": "Claude Code runs the kit."},
    {"id": "claude-signin", "stage": "start", "title": "Claude sign-in",
     "checks": "Claude Code is signed in", "needs": ["claude-code"],
     "check": {"cmd": ["claude", "auth", "status", "--json"], "expect": r'"loggedIn"\s*:\s*true',
               "ok": "signed in", "bad": "not signed in"},
     "fix": "person", "person": "Sign in yourself: type `claude auth login` in a terminal tab and finish in the browser.",
     "why": "Claude Code needs a sign-in to run tasks."},
    {"id": "kit", "stage": "start", "title": "The kit (zeroe-agentic)",
     "checks": "the zeroe-agentic plugin is installed", "check": {"maccheck": "The kit"}, "fix": "person",
     "why": "The kit holds /setup-mac itself, the skills, the reviewers and the hooks."},
    {"id": "github-signin", "stage": "start", "title": "GitHub sign-in",
     "checks": "gh is signed in", "check": {"maccheck": "GitHub sign-in"}, "fix": "person",
     "why": "Pull requests, CI and project setup all need it."},
    {"id": "atlassian", "stage": "start", "title": "Atlassian connector",
     "checks": "`claude mcp list` shows Atlassian connected", "needs": ["claude-signin"],
     "check": {"cmd": ["claude", "mcp", "list"], "expect": r"(?im)atlassian.*connected",
               "ok": "connected", "bad": "not connected"},
     "fix": "person",
     "person": "On claude.ai, add the Atlassian connector under Settings, Connectors, and sign in to Atlassian in the browser. Then start a new Claude Code session with `claude --dangerously-skip-permissions`.",
     "why": "PRDs and docs are read from Confluence."},
    {"id": "super-designer", "stage": "start", "title": "super-designer skill",
     "checks": "the super-designer plugin is installed for this Claude account",
     "check": {"glob": ["{claude_dir}/plugins/synced/*/super-designer*/skills/super-designer/SKILL.md",
                        "{claude_dir}/plugins/cache/*/super-designer/*/skills/super-designer/SKILL.md",
                        "{claude_dir}/skills/super-designer/SKILL.md"],
               "ok": "installed", "bad": "not installed"},
     "fix": "person",
     "person": "Add super-designer to this Claude account (it is shared with Anyone at Zeroe; it is added per account). How a new Mac gets it is still to check: if you do not see it, say so and the owner adds it.",
     "why": "Every screen is designed and reviewed with it (decision 86)."},
    {"id": "orca", "stage": "start", "title": "Orca",
     "checks": "the orca command is on PATH", "check": {"maccheck": "Orca"}, "fix": "person",
     "why": "The loop runs workers in Orca."},
    {"id": "orca-phone", "stage": "start", "title": "Orca sign-in and phone",
     "checks": "Orca is signed in and the phone is paired", "markable": True,
     "check": {"none": "no command can read the Orca sign-in or the phone pairing"},
     "fix": "person",
     "person": "Open Orca and sign in if it asks. Pair the phone: in Orca, open the mobile pairing and scan its code with Orca Mobile. Check from the phone, off wifi, that this project shows. Then tell me, and I record it.",
     "why": "You watch and steer work from the phone."},
    {"id": "git", "stage": "start", "title": "git",
     "checks": "git runs", "check": {"maccheck": "git"}, "fix": "person",
     "why": "Every repo needs it."},
    {"id": "homebrew", "stage": "start", "title": "Homebrew",
     "checks": "brew runs",
     "check": {"cmd": ["brew", "--version"], "expect": r"^Homebrew", "show": True},
     "fix": "person", "sudo": True,
     "person": 'Install Homebrew yourself, because it asks for your Mac password: in a terminal tab, paste `/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"` (the command on brew.sh), type your password when it asks, then run the "Next steps" lines it prints and open a new terminal.',
     "why": "Node is installed with it."},

    {"id": "node", "stage": "tools", "title": "Node",
     "checks": "node runs", "needs": ["homebrew"],
     "check": {"cmd": ["node", "--version"], "expect": r"^v\d+", "show": True},
     "fix": [["brew", "install", "node"]],
     "why": "Install Node with Homebrew: the duplicate-code check (jscpd) and project tooling need it."},
    {"id": "gstack", "stage": "tools", "title": "gstack " + GSTACK_TAG,
     "checks": "gstack is in ~/.claude/skills/gstack at the pinned version and commit", "needs": ["git"],
     "check": {"head": "{gstack}", "file": "{gstack}/VERSION", "expect": r"^1\.107\.0\.0\s*$",
               "ok": "1.107.0.0", "bad": "not at 1.107.0.0"},
     "fix": [["cp", "-p", "{claude_dir}/settings.json", "{claude_dir}/settings.json.before-gstack"],
             ["git", "clone", "--branch", GSTACK_TAG, "--depth", "1", GSTACK_URL, "{gstack}"],
             {"head": "{gstack}"},
             {"argv": ["./setup", "--pack", "design", "--include", "build-check", "--no-prefix",
                       "--no-plan-tune-hooks"], "cwd": "{gstack}"}],
     "optional_first": True,
     "why": "Download gstack at the pinned version, check it is the pinned commit before anything in it runs, and set it up with the kit's options (decision 4); settings.json is copied first. A folder already there is never overwritten."},
    {"id": "gstack-redact", "stage": "tools", "title": "gstack credential check before a push",
     "checks": "redact_prepush_hook is true in ~/.gstack/config.yaml", "needs": ["gstack"],
     "check": {"file": "{home}/.gstack/config.yaml", "expect": r"(?m)^redact_prepush_hook:\s*true\s*$", "ok": "on", "bad": "off"},
     "fix": [["{gstack}/bin/gstack-config", "set", "redact_prepush_hook", "true"]],
     "why": "Turn on gstack's check for credentials before each push (kept on by the owner, 7 Dec 2026)."},
    {"id": "gstack-telemetry", "stage": "tools", "title": "gstack telemetry off",
     "checks": "telemetry is off in ~/.gstack/config.yaml", "needs": ["gstack"],
     "check": {"file": "{home}/.gstack/config.yaml", "expect": r"(?m)^telemetry:\s*off\s*$", "ok": "off", "bad": "not off"},
     "fix": [["{gstack}/bin/gstack-config", "set", "telemetry", "off"]],
     "why": "Keep gstack from sending usage data."},
    {"id": "jscpd", "stage": "tools", "title": "Duplicate-code check (jscpd 5.4.3)",
     "checks": "the starter template's pinned jscpd installs and prints 5.4.3", "needs": ["node"],
     "skip": {"file": "{kit}/templates/project/package.json", "expect": r'"jscpd"\s*:\s*"5\.4\.3"',
              "reason": "skipped: the starter template does not pin jscpd 5.4.3 yet"},
     "check": {"cmd": ["{state}/setup-mac/jscpd-check/node_modules/.bin/jscpd", "--version"],
               "expect": r"(?<![\w.+-])5\.4\.3(?![\w.+-])", "show": True},
     "fix": [["mkdir", "-p", "{state}/setup-mac/jscpd-check"],
             ["cp", "{kit}/templates/project/package.json", "{kit}/templates/project/package-lock.json",
              "{state}/setup-mac/jscpd-check/"],
             {"argv": ["npm", "ci", "--ignore-scripts", "--no-audit", "--no-fund"],
              "cwd": "{state}/setup-mac/jscpd-check"}],
     "why": "Install the template's packages in a scratch folder outside any repo, to prove a new project gets jscpd 5.4.3 (decision 44)."},
    {"id": "ts-server", "stage": "tools", "title": "TypeScript language server 6.1.0",
     "checks": "typescript-language-server runs at 6.1.0", "needs": ["node"],
     "check": {"cmd": ["typescript-language-server", "--version"], "expect": r"^6\.1\.0\b", "show": True},
     "fix": [["npm", "install", "--global", "--ignore-scripts", "typescript-language-server@6.1.0"]],
     "why": "Install the pinned language server, so sessions in a template project get code navigation (KIT-200)."},
    {"id": "ts-plugin", "stage": "tools", "title": "TypeScript code-intelligence plugin",
     "checks": "typescript-lsp@claude-plugins-official is installed", "needs": ["claude-signin"],
     "check": {"file": "{claude_dir}/plugins/installed_plugins.json", "expect": r'"typescript-lsp@claude-plugins-official"',
               "ok": "installed", "bad": "not installed"},
     "fix": [["claude", "plugin", "install", "typescript-lsp@claude-plugins-official"]],
     "why": "Install the plugin the starter template switches on, so its sessions find the language server (KIT-200)."},
    {"id": "zeroe-ledger", "stage": "tools", "title": "Zeroe edition of Ledger",
     "checks": "/zeroe-ledger ships inside the kit (nothing to install; Project Ledger is never installed)",
     "check": {"exists": "{kit}/skills/zeroe-ledger/SKILL.md", "ok": "shipped in the kit", "bad": "missing from the kit"},
     "fix": "person",
     "person": "The kit looks incomplete: reinstall it for the selected tool and restart it. Do not install Project Ledger.",
     "why": "Every task is a Ledger session (decisions 33 and 80)."},
    {"id": "secrets", "stage": "tools", "title": "Secrets folder",
     "checks": "~/.zeroe-agentic/secrets/ exists, private to this user",
     "check": {"private_dir": "{state}/secrets"},
     "fix": [["mkdir", "-p", "-m", "700", "{state}/secrets"], ["chmod", "700", "{state}/secrets"]],
     "why": "Make the private folder where a project's development keys live, outside every repo."},
    {"id": "hookspath", "stage": "tools", "title": "Push guard in the kit repo",
     "checks": "core.hooksPath is hooks in this copy of the kit's repo", "needs": ["git"],
     "skip": {"repo": True, "reason": "skipped: not run inside a copy of the kit's repo"},
     "check": {"cmd": ["git", "-C", "{repo}", "config", "core.hooksPath"], "expect": r"^hooks\s*$",
               "ok": "hooks", "bad": "not set to hooks"},
     "fix": [["git", "-C", "{repo}", "config", "core.hooksPath", "hooks"]],
     "why": "Switch on the guard that refuses a push to prod; the setting belongs to each copy."},
    {"id": "telemetry", "stage": "tools", "title": "Usage telemetry", "always": True, "needs": ["claude-signin"],
     "checks": "the receiver key, the telemetry settings of every Claude account in the profile, the "
               "receiver's copy, its launch agent, and the launch agent loaded",
     "check": {"telemetry": True}, "fix": {"telemetry": True},
     "done_note": "Restart running Claude Code sessions with `claude --dangerously-skip-permissions` to read the new settings.",
     "why": "Make this Mac's receiver key once, set Claude Code's telemetry settings in each account's user "
            "settings (a backup first), copy the receiver to a fixed place and start it at login on "
            "127.0.0.1:4318, so /usage-report has numbers (plan task \"Track time and tokens per project\")."},

    {"id": "filevault", "stage": "macos", "title": "FileVault", "always": True,
     "checks": "fdesetup status says FileVault is On",
     "check": {"cmd": ["fdesetup", "status"], "expect": r"FileVault is On", "ok": "on", "bad": "off"},
     "fix": "person",
     "person": "Turn on FileVault: System Settings, Privacy & Security, FileVault, Turn On. Keep the recovery key somewhere safe, never in a repo.",
     "why": "A lost Mac must not give up its disk."},
    {"id": "screen-lock", "stage": "macos", "title": "Screen lock", "always": True,
     "checks": "the screen locks and asks for the password straight away",
     "check": {"cmd": ["sysadminctl", "-screenLock", "status"], "expect": r"screenLock delay is immediate",
               "ok": "asks straight away", "bad": "does not ask straight away"},
     "fix": "person",
     "person": "System Settings, Lock Screen: set \"Require password after screen saver begins or display is turned off\" to Immediately.",
     "why": "An open lid must not open the Mac."},
    {"id": "find-my", "stage": "macos", "title": "Find My Mac", "always": True,
     "checks": "Find My Mac is on for this Mac's Apple account",
     "check": {"cmd": ["defaults", "export", "MobileMeAccounts", "-"], "parse": "findmy", "ok": "on", "bad": "off"},
     "fix": "person",
     "person": "System Settings, your name, iCloud, Find My Mac: turn it on.",
     "why": "A lost Mac can be found, locked or wiped."},
    {"id": "auto-updates", "stage": "macos", "title": "Automatic macOS updates off", "markable": True,
     "checks": "macOS does not install updates on its own",
     "check": {"cmd": ["defaults", "read", "/Library/Preferences/com.apple.SoftwareUpdate",
                       "AutomaticallyInstallMacOSUpdates"], "expect": r"^0\s*$", "ok": "off", "bad": "on, or not readable"},
     "fix": "person",
     "person": "System Settings, General, Software Update, the (i) next to Automatic updates: turn off \"Install macOS updates\". Then tell me, and I record it (the settings file can disagree with the screen).",
     "why": "A restart must never happen while work runs unattended."},
    {"id": "login-items", "stage": "macos", "title": "Orca and keep-awake at login", "markable": True,
     "checks": "Orca and a keep-awake app are in Login Items",
     "check": {"none": "reading Login Items raises a macOS permission prompt"},
     "fix": "person",
     "person": "System Settings, General, Login Items: add Orca and your keep-awake app, and switch the keep-awake app on while on power. Then tell me, and I record it.",
     "why": "After a restart the loop's tools come back by themselves."},
    {"id": "hooks", "stage": "macos", "title": "Plugins and hooks", "always": True, "markable": True,
     "checks": "no plugin or hook that sends data out is on without your yes",
     "check": {"cmd": ["bash", str(HOOK_CHECK), "--project", "{home}"], "parse": "hooks"},
     "fix": "person",
     "person": "Read the hook list I show. For each line flagged NETWORK, say whether it may stay on; turn off any you say no to in /plugin. Then tell me, and I record your yes for this list.",
     "why": "Keep only the hooks the loop needs, and nothing that sends data out without a yes."},
]
BY_ID = {s["id"]: s for s in STEPS}
OPTIONAL_PREFERENCES = ("find-my", "auto-updates", "login-items")


class Refused(Exception):
    """A usage error or an unsafe path: print the message and exit 2."""


# ---------- where things live

def state_dir():
    raw = os.environ.get("ZEROE_AGENTIC_DIR") or str(Path.home() / ".zeroe-agentic")
    if CONTROL.search(raw):
        raise Refused("ZEROE_AGENTIC_DIR holds a control character.")
    p = Path(raw).expanduser()
    if not p.is_absolute():
        raise Refused("ZEROE_AGENTIC_DIR must be an absolute path.")
    return p


def kit_repo(start):
    """The copy of the kit's repo around `start`: a folder with .git and the zeroe-agentic manifest."""
    p = Path(start).resolve()
    for d in [p] + list(p.parents):
        manifest = d / ".claude-plugin" / "plugin.json"
        if (d / ".git").exists() and manifest.is_file():
            try:
                if json.loads(manifest.read_text(encoding="utf-8")).get("name") == "zeroe-agentic":
                    return d
            except (OSError, ValueError, AttributeError):
                return None
            return None
    return None


def context(repo_arg):
    home = Path.home()
    claude_dir = Path(os.environ.get("CLAUDE_CONFIG_DIR") or home / ".claude")
    if repo_arg is not None:
        repo = kit_repo(repo_arg)
        if repo is None:
            raise Refused("--repo is not a copy of the kit's repo: %s" % repo_arg)
    else:
        repo = kit_repo(os.getcwd())
    return {"home": str(home), "claude_dir": str(claude_dir), "state": str(state_dir()),
            "kit": str(KIT), "repo": str(repo) if repo else None,
            "gstack": str(claude_dir / "skills" / "gstack")}


def expand(s, ctx):
    for k, v in ctx.items():
        if v is not None:
            s = s.replace("{%s}" % k, v)
    return s


def fix_commands(step, ctx):
    out = []
    for c in step["fix"]:
        c = c if isinstance(c, dict) else {"argv": c}
        if "head" in c:
            out.append({"head": expand(c["head"], ctx), "optional": False})
            continue
        out.append({"argv": [expand(a, ctx) for a in c["argv"]],
                    "cwd": expand(c["cwd"], ctx) if c.get("cwd") else None,
                    "optional": bool(c.get("optional"))})
    if step.get("optional_first") and out:
        out[0]["optional"] = True
    return out


# ---------- the progress file

def progress_path():
    return state_dir() / "setup-mac" / "progress.json"


def load_progress():
    f = progress_path()
    if f.is_symlink():
        raise Refused("Refusing a progress file that is a link: %s" % f)
    try:
        data = json.loads(f.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {"version": 1, "steps": {}}
    except (OSError, ValueError) as e:
        raise Refused("Cannot read the progress file %s (%s). Move it aside and run again." % (f, e))
    if not isinstance(data, dict) or not isinstance(data.get("steps"), dict):
        raise Refused("The progress file %s is not in the expected shape. Move it aside and run again." % f)
    return data


def save_progress(data):
    f = progress_path()
    for d in (f.parent.parent, f.parent):
        d.mkdir(mode=0o700, parents=True, exist_ok=True)
        if d.is_symlink():
            raise Refused("Refusing a folder that is a link: %s" % d)
    os.chmod(str(f.parent), 0o700)
    if f.is_symlink():
        raise Refused("Refusing a progress file that is a link: %s" % f)
    fd, tmp = tempfile.mkstemp(dir=str(f.parent), prefix=".progress-")
    with os.fdopen(fd, "w", encoding="utf-8") as h:
        json.dump(data, h, indent=2, sort_keys=True)
        h.write("\n")
    os.replace(tmp, str(f))


def now():
    return time.strftime("%Y-%m-%d %H:%M", time.localtime())


# ---------- running and checking

def run(argv, cwd=None, timeout=CHECK_TIMEOUT, env=None, *, stderr=subprocess.STDOUT):
    """(exit code, output with stderr merged by default), or (None, why) on failure to run."""
    try:
        p = subprocess.run(argv, cwd=cwd, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                           stderr=stderr, timeout=timeout, check=False)
    except FileNotFoundError:
        return None, "%s not found" % os.path.basename(argv[0])
    except subprocess.TimeoutExpired:
        return None, "%s took longer than %d s" % (os.path.basename(argv[0]), timeout)
    except OSError as e:
        return None, "%s cannot run (%s)" % (os.path.basename(argv[0]), e.strerror or e)
    return p.returncode, p.stdout.decode("utf-8", "replace")


def head_at_pin(folder):
    """(ok, what I found): is the git checkout in folder at GSTACK_COMMIT? A moved tag is refused."""
    rc, out = run(["git", "-C", folder, "rev-parse", "HEAD"])
    head = out.strip().splitlines()[0].strip() if rc == 0 and out.strip() else ""
    if not re.fullmatch(r"[0-9a-f]{40}", head):
        return False, "not a git checkout at the pinned commit %s" % GSTACK_COMMIT_SHORT
    if head != GSTACK_COMMIT:
        return False, "at commit %s, not the pinned commit %s: the tag %s may have moved" % (
            head[:12], GSTACK_COMMIT_SHORT, GSTACK_TAG)
    return True, "commit %s" % head[:12]


def first_line(text):
    lines = [l.strip() for l in text.strip().splitlines() if l.strip()]
    return lines[0][:80] if lines else ""


_MAC = {}


def mac_check():
    """The /zeroe-start Mac check's rows, by name, run once (reused, not copied)."""
    if "rows" not in _MAC:
        rc, out = run([sys.executable, "-I", str(MAC_CHECK), "--json"])
        try:
            _MAC["rows"] = {r["name"]: r for r in json.loads(out)["checks"]} if rc in (0, 1) else {}
        except (ValueError, KeyError, TypeError):
            _MAC["rows"] = {}
    return _MAC["rows"]


def network_lines(out):
    """The hook check's NETWORK lines for hooks and plugins that are on, whitespace folded."""
    keep = []
    for line in out.splitlines():
        s = line.strip()
        label, marker, _ = s.partition("  NETWORK: ")
        if not marker or label.endswith(" (off)"):
            continue
        keep.append(re.sub(r"\s+", " ", s))
    return sorted(keep)


def fingerprint(lines):
    return hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()[:16]


def find_my_on(out):
    try:
        data = plistlib.loads(out.encode("utf-8"))
    except Exception:  # plistlib raises several kinds on bad input
        return False
    for acct in data.get("Accounts", []) if isinstance(data, dict) else []:
        for svc in acct.get("Services", []) if isinstance(acct, dict) else []:
            if isinstance(svc, dict) and svc.get("Name") == "FIND_MY_MAC" and svc.get("Enabled"):
                return True
    return False


def check(step, ctx):
    """(ok, what I found, extra). extra is the hook fingerprint for the hooks step, else None."""
    c = step["check"]
    ok_text, bad_text = c.get("ok", "as it should be"), c.get("bad", "not yet")
    if "none" in c:
        return False, "not checked: " + c["none"], None
    if "telemetry" in c:
        parts = telemetry_parts(ctx)
        return all(s == "done" for _, s, _ in parts), telemetry_found(parts), None
    if "maccheck" in c:
        r = mac_check().get(c["maccheck"])
        if not r:
            return False, "the Mac check did not run", None
        return r["status"] == "ready", r["found"], r.get("fix") or None
    if "exists" in c:
        ok = Path(expand(c["exists"], ctx)).exists()
        return ok, ok_text if ok else bad_text, None
    if "glob" in c:
        esc = {k: (glob.escape(v) if v else v) for k, v in ctx.items()}
        ok = any(glob.glob(expand(p, esc)) for p in c["glob"])
        return ok, ok_text if ok else bad_text, None
    if "private_dir" in c:
        d = Path(expand(c["private_dir"], ctx))
        if d.is_symlink() or not d.is_dir():
            return False, "not there", None
        mode = d.stat().st_mode & 0o777
        return mode == 0o700, "private (700)" if mode == 0o700 else "there, but mode %o" % mode, None
    if "head" in c:
        ok, found = head_at_pin(expand(c["head"], ctx))
        if not ok:
            return False, found, None
    if "file" in c:
        try:
            text = Path(expand(c["file"], ctx)).read_text(encoding="utf-8", errors="replace")
        except OSError:
            return False, "file not there", None
        ok = bool(re.search(c["expect"], text))
        return ok, ok_text if ok else bad_text, None
    argv = [expand(a, ctx) for a in c["cmd"]]
    rc, out = run(argv)
    if rc is None:
        return False, out, None
    if c.get("parse") == "findmy":
        ok = find_my_on(out)
        return ok, ok_text if ok else bad_text, None
    if c.get("parse") == "hooks":
        if rc != 0:
            return False, "the hook check did not run (exit %s)" % rc, None
        lines = network_lines(out)
        if not lines:
            return True, "nothing that sends data out is on", fingerprint(lines)
        return False, "%d NETWORK line(s) need your yes" % len(lines), fingerprint(lines)
    ok = rc == 0 and bool(re.search(c["expect"], out))
    if c.get("show"):
        return ok, first_line(out) or bad_text, None
    return ok, ok_text if ok else bad_text, None


def skipped(step, ctx):
    """The reason the step does not apply here, or None."""
    name = step["id"]
    codex, claude = shutil.which("codex"), shutil.which("claude")
    if name == "agent" and (codex or claude):
        return "skipped: agent detected"
    if name.startswith("codex") and not codex:
        return "skipped: no Codex"
    if not claude and name in {"claude-code", "claude-signin", "kit", "atlassian", "super-designer",
                              "gstack", "gstack-redact", "gstack-telemetry", "ts-plugin",
                              "ts-server", "telemetry", "hooks"}:
        return "skipped: no Claude Code"
    if ctx["starter"] and name in {"atlassian", "super-designer", "orca-phone", "gstack",
                                   "gstack-telemetry", "gstack-redact", "ts-plugin", "ts-server",
                                   "telemetry", "auto-updates", "login-items"}:
        return "skipped: optional for a first project"
    if ctx["starter"] and name == "homebrew" and shutil.which("node") and shutil.which("npm"):
        return "skipped: Node and npm already installed"
    s = step.get("skip")
    if not s:
        return None
    if s.get("repo"):
        return s["reason"] if ctx["repo"] is None else None
    try:
        text = Path(expand(s["file"], ctx)).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return s["reason"]
    return None if re.search(s["expect"], text) else s["reason"]


def person_text(step, extra):
    if step.get("person"):
        return step["person"]
    if step["check"].get("maccheck"):
        return extra or mac_check().get(step["check"]["maccheck"], {}).get("fix") or "See the Mac check's fix."
    return "See the step's check."


def stop_line(step_id, rec):
    return ("STOP (handoff): step %s is blocked: %s. Write a handoff note with the handoff skill, report it, "
            "and do not look for a way round. Once the cause is fixed, run --reset %s."
            % (step_id, rec.get("reason", "it failed twice"), step_id))


# ---------- the telemetry step (plan task "Track time and tokens per project")
#
# Claude Code sends its usage numbers over OpenTelemetry to the kit's receiver on this Mac
# (skills/usage-report/2026-12-06-usage-receiver.py), which takes a batch only with this Mac's
# shared key. The variables must be in user settings or the shell: Claude Code ignores them in a
# repo's .claude/settings.json (https://code.claude.com/docs/en/monitoring-usage). The key is never
# printed, logged, put in a progress record or passed on a command line: it goes from its file into
# each account's settings.json by this script alone. No message here names a path or the key, so
# a message can go into the progress file as it is.

RECEIVER_SRC = KIT / "skills" / "usage-report" / "2026-12-06-usage-receiver.py"
PROFILE_PY = KIT / "skills" / "coordinate" / "2026-12-11-profile.py"
RECEIVER_LABEL = "io.zeroe.usage-receiver"   # PR #35's label
RECEIVER_PORT = 4318
RECEIVER_PYTHON = "/usr/bin/python3"         # macOS's own, which a launch agent finds without a PATH
KEY_MIN = 16                                  # the receiver's own floor, in characters
SETTINGS_BACKUP = "settings.json.before-telemetry"
LAUNCHCTL_TRIES = 3


class PartBlocked(Exception):
    """A part only the person can unblock. The message names no path and never the key."""


def telemetry_env(key):
    """The settings PR #41 lists, with this Mac's key in the header."""
    return {
        "CLAUDE_CODE_ENABLE_TELEMETRY": "1",
        "OTEL_METRICS_EXPORTER": "otlp",
        "OTEL_LOGS_EXPORTER": "none",
        "OTEL_EXPORTER_OTLP_METRICS_PROTOCOL": "http/json",
        "OTEL_EXPORTER_OTLP_METRICS_ENDPOINT": "http://127.0.0.1:%d/v1/metrics" % RECEIVER_PORT,
        "OTEL_METRICS_INCLUDE_REPOSITORY": "true",
        "OTEL_EXPORTER_OTLP_HEADERS": "Authorization=Bearer " + key,
    }


def tele_paths(ctx):
    state = Path(ctx["state"])
    return {"key": state / "usage" / "receiver-key", "receiver": state / "bin" / "usage-receiver.py",
            "log": state / "usage-receiver.log",
            "plist": Path(ctx["home"]) / "Library" / "LaunchAgents" / (RECEIVER_LABEL + ".plist")}


def account_dirs(ctx):
    """Each Claude account's config folder, from the profile through the kit's reader: an account's
    orcaProfileHome, or ~/.claude for one without. With no accounts in the profile, the active one."""
    try:
        sys.dont_write_bytecode = True
        spec = importlib.util.spec_from_file_location("zeroe_profile", str(PROFILE_PY))
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        accounts = mod.load()["settings"].get("accounts")
    except Exception as e:  # the reader cannot run: nothing is guessed
        raise PartBlocked("the profile reader could not run (%s)" % e.__class__.__name__)
    if not accounts:
        dirs = [Path(ctx["claude_dir"])]
    else:
        dirs = [Path(os.path.expanduser(a["orcaProfileHome"])) if a.get("orcaProfileHome")
                else Path(ctx["home"]) / ".claude" for a in accounts]
    out, seen = [], set()
    for d in dirs:
        r = os.path.realpath(str(d))
        if r not in seen:
            seen.add(r)
            out.append(d)
    return out


def read_key(path):
    """(state, key). state: missing, empty, loose (good, but not mode 600) or ok."""
    if not os.path.lexists(str(path)):
        return "missing", None
    try:
        fd = os.open(str(path), os.O_RDONLY | os.O_NOFOLLOW)
    except OSError:
        raise PartBlocked("the receiver key file is a link or cannot be opened")
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_uid != os.getuid():
            raise PartBlocked("the receiver key file is not a file this user owns")
        key = os.read(fd, 4096).decode("ascii", "replace").strip()
    finally:
        os.close(fd)
    if not key:
        return "empty", None
    if len(key) < KEY_MIN or CONTROL.search(key) or " " in key:
        raise PartBlocked("the receiver key is too short or malformed; check the key file, move it aside, "
                          "then run --reset telemetry")
    return ("ok" if st.st_mode & 0o777 == 0o600 else "loose"), key


def private_dir(d):
    """Make d (and its parents) if missing; d itself is private to this user (700)."""
    d.mkdir(mode=0o700, parents=True, exist_ok=True)
    if d.is_symlink() or not d.is_dir():
        raise PartBlocked("a folder under the kit folder is a link or not a folder")
    os.chmod(str(d), 0o700)


def make_key(path, replace):
    """A new key, 32 random bytes, written whole to a 600 file and moved into place. Without
    replace, it is linked in and an existing key wins (as the receiver does)."""
    private_dir(path.parent)
    fd, tmp = tempfile.mkstemp(prefix=".receiver-key.", dir=str(path.parent))   # made with 600
    try:
        try:
            os.write(fd, (secrets.token_urlsafe(32) + "\n").encode())
            os.fsync(fd)
        finally:
            os.close(fd)
        if replace:
            os.replace(tmp, str(path))
        else:
            try:
                os.link(tmp, str(path))
            except FileExistsError:
                pass
    finally:
        if os.path.lexists(tmp):
            os.unlink(tmp)


def read_settings(d):
    """(file, its text or None, its data) for an account folder's settings.json."""
    if d.is_symlink() or not d.is_dir():
        raise PartBlocked("an account's config folder named in the profile is missing")
    f = d / "settings.json"
    if f.is_symlink():
        raise PartBlocked("an account's settings.json is a link, which is left alone")
    try:
        text = f.read_text(encoding="utf-8")
    except FileNotFoundError:
        return f, None, {}
    except (OSError, UnicodeDecodeError):
        raise PartBlocked("an account's settings.json cannot be read")
    try:
        data = json.loads(text) if text.strip() else {}
    except ValueError:
        raise PartBlocked("an account's settings.json does not parse as JSON")
    if not isinstance(data, dict) or not isinstance(data.get("env", {}), dict):
        raise PartBlocked("an account's settings.json is not an object with an env object")
    return f, text, data


def settings_needed(data, want):
    env = data.get("env") or {}
    return sorted(k for k, v in want.items() if env.get(k) != v)


def write_file(path, data, mode):
    """data to path in one step: a temporary file in the same folder, then a rename."""
    fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix="." + path.name + ".")
    try:
        with os.fdopen(fd, "wb") as h:
            h.write(data)
            h.flush()
            os.fsync(h.fileno())
        os.chmod(tmp, mode)
        os.replace(tmp, str(path))
    finally:
        if os.path.lexists(tmp):
            os.unlink(tmp)


# ---------- the owner's Codex plugin install and refresh

CODEX_RECEIPT = ".codex-marketplace-install.json"
CODEX_RECEIPT_LIMIT = 4096
CODEX_MARKET = "zeroe"
CODEX_PLUGIN = "zeroe-agentic@" + CODEX_MARKET
CODEX_STORE_PATHS = (Path(".tmp/marketplaces") / CODEX_MARKET,
                     Path("plugins/cache") / CODEX_MARKET / "zeroe-agentic")
CODEX_FALLBACK_KEY = "project_doc_fallback_filenames"


def git(*args, cwd=None):
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_OPTIONAL_LOCKS="0", GIT_NO_REPLACE_OBJECTS="1",
               GIT_NO_LAZY_FETCH="1")
    for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY"):
        env.pop(key, None)
    rc, out = run(["git", *args], env=env, cwd=cwd, stderr=subprocess.DEVNULL)
    if rc != 0:
        raise Refused("Could not read the kit's Git history. Check Git and repository access.")
    return out.strip()


def revision(root):
    if (root / ".git").is_symlink():
        raise Refused("Unexpected Git metadata link.")
    if (root / ".git").is_dir():
        return git("rev-parse", "--verify", "HEAD", cwd=root)
    return ""


def check_codex_receipt(path, marketplace, commit):
    """Codex 0.178.0 writes this on Git upgrade. Never derive identity or HEAD from it."""
    def unique(pairs):
        fields = dict(pairs)
        if len(fields) != len(pairs):
            raise ValueError()
        return fields

    try:
        with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as stream:
            info = os.fstat(stream.fileno())
            if (not stat.S_ISREG(info.st_mode) or info.st_nlink != 1
                    or info.st_mode & (0o111 | stat.S_IWOTH | 0o7000) or info.st_size > CODEX_RECEIPT_LIMIT):
                raise ValueError()
            data = stream.read(CODEX_RECEIPT_LIMIT + 1)
        if (len(data) <= CODEX_RECEIPT_LIMIT and marketplace.get("ref") in (None, "main", "prod")
                and marketplace.get("sparse_paths", []) == []
                and json.loads(data.decode("utf-8"), object_pairs_hook=unique) == {
                    "source_type": "git", "source": marketplace["source"],
                    "ref_name": marketplace.get("ref"), "sparse_paths": [], "revision": commit}):
            return
    except (OSError, ValueError, RecursionError):
        pass
    raise Refused("Cannot verify the Codex Git marketplace receipt.")


def digest(root, *, package=False, commit=None, marketplace=None):
    """Compare local copies including uncommitted files. Ignore tool housekeeping."""
    h = hashlib.sha256()
    tracked = {}
    if commit:
        for line in git("ls-tree", "-rz", commit, cwd=root).split("\0")[:-1]:
            info, name = line.split("\t", 1)
            mode, kind, oid = info.split()
            tracked[name] = (mode, oid)
    for folder, dirs, files in os.walk(root, onerror=raise_error):
        if package:
            for name in dirs + files:
                path = Path(folder) / name
                if path.is_symlink() or not (path.is_dir() or path.is_file()):
                    raise Refused("The kit contains a link or special file.")
            if commit and (CODEX_RECEIPT in files or CODEX_RECEIPT in dirs):
                if (Path(folder) != root or CODEX_RECEIPT in tracked or CODEX_RECEIPT in dirs
                        or not isinstance(marketplace, dict)):
                    raise Refused("Unexpected Codex Git marketplace receipt.")
                check_codex_receipt(root / CODEX_RECEIPT, marketplace, commit)
                files.remove(CODEX_RECEIPT)
            if Path(folder) != root:
                h.update(os.fsencode(Path(folder).relative_to(root)) + b"/\0")
        dirs[:] = sorted(d for d in dirs if d not in (".git", "__pycache__") or
                         (package and d == ".git" and Path(folder) != root))
        links = [d for d in dirs if (Path(folder) / d).is_symlink()]
        for name in sorted(files + links):
            if name in (".git", ".DS_Store", ".orphaned_at", ".in_use") or name.endswith(".pyc"):
                continue
            path = Path(folder) / name
            h.update(os.fsencode(path.relative_to(root)) + b"\0")
            if path.is_symlink():
                h.update(b"link" + os.fsencode(os.readlink(path)))
            else:
                h.update(bytes([path.stat().st_mode & 0o111]))
                data = path.read_bytes()
                h.update(hashlib.sha256(data).digest())
                if commit:
                    mode = "100755" if path.stat().st_mode & 0o111 else "100644"
                    oid = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
                    if tracked.pop(path.relative_to(root).as_posix(), None) != (mode, oid):
                        raise Refused("Kit content differs from its Git commit.")
    if tracked:
        raise Refused("The Git kit is incomplete.")
    return h.hexdigest()


def raise_error(error):
    raise error


def codex_source(config, *, enabled=True):
    # Reading the CLI-written tables directly keeps even Codex's temp files out of --check.
    text = config.read_text(encoding="utf-8")
    try:
        import tomllib
    except ImportError:  # Apple's Python 3.9. Only the scalar forms written by Codex.
        tables = {}
        table = {}
        for line in text.splitlines():
            line = line.strip()
            if line.startswith("["):
                table = tables.setdefault(line, {})
            elif "=" in line:
                key, value = line.split("=", 1)
                if key.strip() in ("source", "ref", "source_type", "enabled", "sparse_paths"):
                    table[key.strip()] = value.strip()
        if enabled and tables.get('[plugins."%s"]' % CODEX_PLUGIN, {}).get("enabled") != "true":
            return
        return {k: json.loads(v) for k, v in tables.get("[marketplaces.zeroe]", {}).items()}
    data = tomllib.loads(text)
    if not enabled or data.get("plugins", {}).get(CODEX_PLUGIN, {}).get("enabled") is True:
        return data.get("marketplaces", {}).get("zeroe", {})


def codex_install_source(ctx, explicit=None):
    """Use the named GitHub marketplace or reuse the existing Claude entry."""
    try:
        if explicit is None:
            known = Path(ctx["claude_dir"]) / "plugins/known_marketplaces.json"
            source = json.loads(known.read_text(encoding="utf-8"))[CODEX_MARKET]["source"]
        else:
            source = {"source": "github", "repo": explicit}
        repo = source["repo"]
        branch = source.get("ref")
        if branch is None:
            precheck = USAGE_PY.with_name("2026-12-06-precheck.sh").read_text(encoding="utf-8")
            branch, = re.findall(r"^KIT_SOURCE_BRANCH=(main|prod)$", precheck, re.M)
        if (source["source"] != "github" or not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo)
                or any(part in (".", "..") or part.startswith("-") for part in repo.split("/"))
                or branch not in ("main", "prod")):
            raise ValueError()
    except (OSError, ValueError, TypeError, KeyError, AttributeError):
        raise Refused("Give the kit's GitHub repository as --codex-source owner/repo or configure the zeroe marketplace in Claude Code.")
    return repo, branch


def codex_environment(home):
    # Keep service authentication with the account. The install needs Git authentication only.
    env = dict(os.environ, CODEX_HOME=str(home), GIT_TERMINAL_PROMPT="0")
    for key in ("CODEX_API_KEY", "OPENAI_API_KEY"):
        env.pop(key, None)
    return env


def account_codex(home):
    """Probe only help before creating any cache, backup or configuration."""
    binary = shutil.which("codex")
    if not binary or not os.path.isabs(binary) or os.environ.get("CODEX_HOME") != str(home):
        raise Refused("Open the selected account's terminal in Orca and check CODEX_HOME and codex. "
                      "If Codex is missing, open Settings > Agents to install it.")
    required = {"marketplace list": (), "marketplace add": ("--ref",), "marketplace upgrade": (),
                "add": (), "list": ("--marketplace",)}
    for command, flags in required.items():
        rc, help_text = run([binary, "plugin", *command.split(), "--help"], cwd=home,
                            env=codex_environment(home))
        options = set(re.findall(r"(?<!\S)--[\w-]+", help_text))
        usage = re.search(r"(?im)^Usage: .*\bplugin " + re.escape(command) + r"(?:\s|$)", help_text)
        if rc != 0 or not usage or not options.issuperset(("--json", *flags)):
            raise Refused("This Codex could not confirm support for 'plugin %s' with the required options. "
                          "Update Codex or install Orca's copy in Settings > Agents, then retry in the "
                          "selected account's terminal." % command)
    return binary


def codex_plugin_command(binary, home, cwd, *args):
    rc, out = run([binary, "plugin", *args, "--json"], cwd=cwd, timeout=FIX_TIMEOUT, env=codex_environment(home),
                  stderr=subprocess.DEVNULL)  # warnings are not part of the JSON response
    step = " ".join(args[:2] if args[0] == "marketplace" else args[:1])
    if rc != 0:
        raise Refused("Codex plugin %s failed. Check the runtime and GitHub marketplace access." % step)
    try:
        result = json.loads(out)
    except ValueError:
        raise Refused("Codex plugin %s did not return JSON." % step)
    if not isinstance(result, dict) or result.get("errors", []) != [] or result.get("warnings", []) != []:
        raise Refused("Codex plugin %s returned an unexpected result." % step)
    return result


def codex_keep_project_rules(rpc):
    config, = rpc({"method": "config/read", "params": {"includeLayers": False}})
    fallbacks = config["config"].get(CODEX_FALLBACK_KEY)
    fallbacks = [] if fallbacks is None else fallbacks
    if not isinstance(fallbacks, list) or not all(isinstance(name, str) for name in fallbacks):
        raise Refused("Codex could not read the project's fallback filenames.")
    if "CLAUDE.md" not in fallbacks:
        result, = rpc({"method": "config/value/write", "params": {
            "keyPath": CODEX_FALLBACK_KEY, "value": [*fallbacks, "CLAUDE.md"], "mergeStrategy": "replace"}})
        if result["status"] != "ok":
            raise Refused("Codex could not enable CLAUDE.md as a project instruction fallback.")


@contextmanager
def kit_install_lock(folder):
    fd = os.open(folder, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise Refused("Another kit install is using this account or its shared plugins.")
        yield
    finally:
        os.close(fd)


def codex_store_paths(home):
    """Orca links just plugins to the user's shared directory. Never follow other redirects."""
    plugins = home / "plugins"
    if plugins.is_symlink():
        expected = Path.home().resolve() / ".codex/plugins"
        try:
            if plugins.resolve(strict=True) != expected or not expected.is_dir():
                raise ValueError()
        except (OSError, RuntimeError, ValueError):
            raise Refused("The Orca plugins link must point to your ~/.codex/plugins directory.")
        plugins = expected
    catalog, cache = CODEX_STORE_PATHS[0], CODEX_STORE_PATHS[1].relative_to("plugins")
    for root, relative in ((home, catalog), (home, catalog.parent / ".staging"), (plugins, cache)):
        path = root
        for part in ("", *relative.parts):
            path = path / part
            if path.is_symlink() or (path.exists() and not path.is_dir()):
                raise Refused("The Codex marketplace or plugin cache path is unsafe.")
    return plugins, home / catalog, plugins / cache


def codex_identity(config, *, enabled=True):
    return marketplace_identity(codex_source(config, enabled=enabled)) if config.exists() else None


def marketplace_identity(source):
    if not source:
        return None
    value = source["source"]
    if source["source_type"] == "local" and Path(value).is_absolute():
        return value, ""
    match = re.fullmatch(r"(?:https://github\.com/|git@github\.com:)([\w.][\w.-]*/[\w.][\w.-]*?)(?:\.git)?", value, re.ASCII)
    branch = source.get("ref") or "main"
    if (source["source_type"] != "git" or not match or branch not in ("main", "prod")
            or any(p in (".", "..") for p in match[1].split("/"))):
        raise Refused("Expected a GitHub or local Zeroe marketplace.")
    return match[1], branch


def codex_git_source(config, identity, *, enabled=True):
    """Bind both stores to one checked configuration, including the exact Git URL."""
    source = codex_source(config, enabled=enabled)
    if not identity or marketplace_identity(source) != identity:
        raise Refused("Codex marketplace source disagrees with its configuration.")
    if identity[1]:
        return {key: source[key] for key in ("source", "ref", "sparse_paths") if key in source}


def codex_package(root, *, git_source):
    """Require the reviewed loader inputs as well as the whole source tree."""
    if root.is_symlink() or not root.is_dir() or (root / "plugin.json").exists():
        raise Refused("Unexpected Codex package layout.")
    commit = revision(root) if git_source else None
    if git_source and not re.fullmatch("[a-f0-9]{40}", commit):
        raise Refused("Cannot verify the Codex kit revision.")
    content = digest(root, package=True, commit=commit, marketplace=git_source)
    for name in (".codex-plugin/plugin.json", ".claude-plugin/plugin.json",
                 ".claude-plugin/marketplace.json", "hooks/hooks.json"):
        if (root / name).read_bytes() != (KIT / name).read_bytes():
            raise Refused("Unexpected kit manifest or hook definition. Check the reviewed checkout.")
    metadata = json.loads((root / ".claude-plugin/plugin.json").read_bytes())
    if (set(metadata) != {"name", "author", "description"} or metadata["name"] != "zeroe-agentic"
            or json.loads((root / ".codex-plugin/plugin.json").read_bytes()) !=
            dict(metadata, skills="./skills/", hooks={"hooks": {}})):
        raise Refused("Expected the skills-only Codex manifest.")
    if not skill_files(KIT) or skill_files(root).keys() != skill_files(KIT).keys():
        raise Refused("Unexpected Codex skill set.")
    return commit, content


def skill_files(root):
    return {"zeroe-agentic:" + p.parent.name: p for p in (root / "skills").glob("*/SKILL.md") if p.is_file()}


def codex_cache(cache, *, git_source):
    if set(cache.iterdir()) != {cache / "local"}:
        raise Refused("Unexpected Codex cache versions.")
    return codex_package(cache / "local", git_source=git_source)


def codex_inventory(rpc, cwd, cache=None):
    """Compare the ordered unrelated definitions. Removing kit entries can renumber them."""
    def read(method):
        result, = rpc({"method": method + "/list", "params": {"cwds": [str(cwd)]}})
        row, = result["data"]
        if (result.get("errors", []) != [] or result.get("warnings", []) != []
                or row["cwd"] != str(cwd) or row["errors"] != [] or row.get("warnings", []) != []
                or not isinstance(row[method], list)):
            raise Refused("Codex reported inventory problems. Check the account before retrying.")
        return row

    hooks = read("hooks")
    if hooks["warnings"] != []:
        raise Refused("Unexpected hook inventory.")
    other = []
    for hook in hooks["hooks"]:
        if hook.get("pluginId") == CODEX_PLUGIN:
            if cache is not None:
                raise Refused("Codex still discovers Zeroe hooks.")
            continue
        if (not hook["source"] or not hook["eventName"] or type(hook["enabled"]) is not bool
                or (hook["source"] == "plugin" and not hook.get("pluginId"))):
            raise Refused("Incomplete hook inventory.")
        other.append({k: v for k, v in hook.items() if k != "displayOrder"})
    if cache is not None:
        expected = skill_files(cache / "local")
        for skill in read("skills")["skills"]:
            if skill.get("pluginId") != CODEX_PLUGIN and skill["name"].startswith("zeroe-agentic:"):
                raise Refused("Conflicting Codex skill identity.")
            if skill.get("pluginId") == CODEX_PLUGIN:
                path = Path(skill["path"])
                if (skill["enabled"] is not True or not path.is_absolute()
                        or expected.pop(skill["name"], None) != path.resolve(strict=True)):
                    raise Refused("Unexpected, duplicate or disabled Codex skill.")
        if expected:
            raise Refused("Codex did not load all kit skills.")
    return other


def codex_refresh_marketplace(plugin, home, requested, ctx):
    marketplaces = plugin("marketplace", "list").get("marketplaces")
    if not isinstance(marketplaces, list):
        raise Refused("Codex could not list its marketplaces.")
    entries = [entry for entry in marketplaces if entry.get("name") == CODEX_MARKET]
    if not entries:
        repo, branch = requested or codex_install_source(ctx)
        added = plugin("marketplace", "add", repo, "--ref", branch)
        if (added.get("marketplaceName") != CODEX_MARKET
                or added.get("installedRoot") != str(home / CODEX_STORE_PATHS[0])
                or type(added.get("alreadyAdded")) is not bool):
            raise Refused("The configured source did not resolve to the kit's zeroe marketplace.")
        if not added["alreadyAdded"]:
            return (repo, branch)
    else:
        entry, = entries
        source = entry.get("marketplaceSource", {})
        config = home / "config.toml"
        identity = codex_identity(config, enabled=False)
        if not identity or source.get("source") != codex_source(config, enabled=False)["source"]:
            raise Refused("Codex marketplace source disagrees with its configuration.")
        if source.get("sourceType") == "local":
            if identity[1] or entry.get("root") != identity[0]:
                raise Refused("Unexpected local marketplace root.")
            print("The zeroe marketplace already uses a local folder. Refreshing the plugin from it and keeping that source.")
            return identity  # Only Git marketplaces support upgrade. Plugin add recopies a local folder.
        if not identity[1] or source.get("sourceType") != "git" or entry.get("root") != str(home / CODEX_STORE_PATHS[0]):
            raise Refused("Codex reported an unexpected source or folder for the zeroe marketplace.")
        if requested and source.get("source") != "https://github.com/%s.git" % requested[0]:
            print("The zeroe marketplace already uses a different Git source. Refreshing from that source.")
        else:
            print("Refreshing zeroe from its configured Git source and ref.")

    refreshed = plugin("marketplace", "upgrade", CODEX_MARKET)
    if refreshed.get("errors") != [] or refreshed.get("selectedMarketplaces") != [CODEX_MARKET]:
        raise Refused("Codex did not refresh the zeroe marketplace.")
    return identity if entries else (repo, branch)


@contextmanager
def kit_backup(stores, files, scratch):
    """Roll back just this tool's kit stores and settings, including newly created paths."""
    originals = {}
    for path in files:
        if path.is_symlink() or (path.exists() and not path.is_file()):
            raise Refused("The kit settings path is unsafe.")
        originals[path] = (path.read_bytes(), stat.S_IMODE(path.stat().st_mode)) if path.exists() else None
    backups = []
    for n, (path, staging) in enumerate(stores):
        backup = staging / ("previous-%d" % n) if path.exists() else None
        if backup is not None:
            shutil.copytree(path, backup, symlinks=True)
        backups.append((path, backup, staging))

    try:
        yield
    except BaseException:
        for n, (path, backup, staging) in enumerate(backups):
            if os.path.lexists(path):
                path.rename(staging / ("failed-%d" % n))
            if backup is not None:
                backup.rename(path)
        for n, (path, original) in enumerate(originals.items()):
            if original is not None:
                write_file(path, *original)
            elif os.path.lexists(path):
                path.rename(scratch / ("failed-file-%d" % n))
        raise


def codex_install_transaction(binary, home, scratch, requested, ctx, rpc, stores, *, move=False, verify=None):
    def plugin(*args):
        return codex_plugin_command(binary, home, scratch, *args)

    config = home / "config.toml"
    (catalog, _), (cache, staging) = stores
    with kit_backup(stores, [config], scratch):
        before = codex_inventory(rpc, scratch)
        require_idle_codex()
        if move:
            # Keep the marketplace registered and the plugin active throughout a branch switch.
            result, = rpc({"method": "config/value/write", "params": {
                "keyPath": "marketplaces.zeroe.ref", "value": requested[1], "mergeStrategy": "replace"}})
            if result["status"] != "ok":
                raise Refused("Codex could not change the zeroe marketplace branch.")
        identity = codex_refresh_marketplace(plugin, home, requested, ctx)
        repo, branch = identity
        source = catalog if branch else Path(repo)
        git_source = codex_git_source(config, identity, enabled=False)
        if (source.resolve() != source
                or cache in source.parents or source in (cache, *cache.parents)):
            raise Refused("The marketplace needs a separate, safe source folder.")
        expected = codex_package(source, git_source=git_source)
        if branch:
            remote = git("ls-remote", "--heads", "https://github.com/%s.git" % repo, "refs/heads/" + branch)
            if remote.split() != [expected[0], "refs/heads/" + branch]:
                raise Refused("Codex did not fetch the configured branch head.")
        require_idle_codex()
        if cache.exists():
            cache.rename(staging / "old-cache")
        plugin("add", CODEX_PLUGIN)
        installed, = plugin("list", "--marketplace", CODEX_MARKET)["installed"]
        if (installed["pluginId"] != CODEX_PLUGIN or installed["enabled"] is not True
                or installed["installed"] is not True or installed["version"] != "local"
                or installed["source"] != {"source": "local", "path": str(source)}
                or installed["marketplaceSource"] != {"sourceType": "git" if branch else "local",
                                                     "source": codex_source(config)["source"]}):
            raise Refused("Codex did not list the expected kit as installed and enabled.")
        codex_keep_project_rules(rpc)
        if (codex_store_paths(home)[1:] != (catalog, cache)
                or codex_cache(cache, git_source=git_source) != expected):
            raise Refused("Installed Codex content differs from its source.")
        if before != codex_inventory(rpc, scratch, cache):
            raise Refused("Other Codex hooks changed. Check the account and policy.")
        if (codex_git_source(config, identity) != git_source
                or codex_package(source, git_source=git_source) != expected):
            raise Refused("The installed Codex package or source changed during verification.")
        require_idle_codex()
        if verify:
            return verify()


CODEX_REVIEW = ('In a fresh Orca Codex terminal on the intended account, check for "Hooks need review". '
                'Only the owner decides after reading every action. Keep hooks active. '
                'Existing chats may retain warnings. Verify a completed turn in the affected Home. '
                'Expect no Zeroe hooks on the skills-only kit and successful expected host hooks. '
                'Legacy kits need a successful Zeroe Stop. Pause on errors or missing evidence.')


def codex_busy():
    """Look across accounts without requesting arguments or exposing process details."""
    if os.environ.get("CODEX_THREAD_ID"):
        return True
    rc, names = run(["ps", "-ww", "-U", str(os.getuid()), "-o", "comm="], stderr=subprocess.DEVNULL)
    if rc != 0 or not names.strip():
        raise Refused("Cannot check for open Codex sessions. Check that ps works and try again.")
    return any(re.search(r"(?:^|/)codex$", name.strip(), re.I) for name in names.splitlines())


def require_idle_codex():
    if codex_busy():
        raise Refused("Finish or close all Codex sessions across accounts before changing the shared kit.")


def install_codex_kit(explicit, ctx, source=None):
    print("Before installing or updating, close all Codex sessions across accounts, including bots. "
          + CODEX_REVIEW, flush=True)
    require_idle_codex()
    usage = runpy.run_path(str(USAGE_PY))
    home, why = usage["orca_codex_home"](explicit)
    if home is None:
        raise Refused(why + ". Use the home Orca supplies to the intended Codex account.")
    requested = codex_install_source(ctx, source) if source is not None else None
    binary = usage["codex_paths"](runtime_override=False)["binary"] or account_codex(home)
    refresh_codex_kit(binary, home, requested, ctx, usage)
    print("Codex kit installed and enabled. Review hooks before returning to the same Home.")
    return 0


def refresh_codex_kit(binary, home, requested, ctx, usage, *, move=False, verify=None):
    try:
        with kit_install_lock(home), ExitStack() as stack:
            plugins, catalog, cache = codex_store_paths(home)
            tmp = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix=".zeroe-kit-", dir=home)))
            cache_tmp = tmp
            if plugins.is_dir():
                # All Orca accounts share this lock. Stage rollback on the same volume as the cache.
                stack.enter_context(kit_install_lock(plugins))
                cache_tmp = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix=".zeroe-kit-", dir=plugins)))

            def rpc(*calls):
                return usage["codex_app_server"](binary, str(tmp), str(home), *calls)
            # Setup locks coordinate installers. They cannot prevent a new Codex session.
            require_idle_codex()
            return codex_install_transaction(binary, home, tmp, requested, ctx, rpc,
                                             ((catalog, tmp), (cache, cache_tmp)), move=move, verify=verify)
    except (OSError, ValueError, KeyError, TypeError, AttributeError, RuntimeError) as exc:
        raise Refused("Codex kit installation could not finish (%s)." % type(exc).__name__)


def write_settings(f, text, data, want):
    """Merge want into the env block, keeping every other key. A backup of the file as it was is
    kept once, before the first change; the file itself becomes 600, since it now holds the key."""
    if text is not None:
        backup = f.parent / SETTINGS_BACKUP
        if not os.path.lexists(str(backup)):
            fd = os.open(str(backup), os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
            with os.fdopen(fd, "w", encoding="utf-8") as h:
                h.write(text)
    if not isinstance(data.get("env"), dict):
        data["env"] = {}
    data["env"].update(want)
    write_file(f, (json.dumps(data, indent=2) + "\n").encode("utf-8"), 0o600)


def same_bytes(path, data):
    if path.is_symlink():
        raise PartBlocked("a file the step writes is a link, which is left alone")
    try:
        return path.read_bytes() == data
    except FileNotFoundError:
        return False
    except OSError:
        raise PartBlocked("a file the step writes cannot be read")


def receiver_source():
    try:
        return RECEIVER_SRC.read_bytes()
    except OSError:
        raise PartBlocked("the kit's usage receiver is missing; reinstall the kit")


def plist_bytes(ctx, p):
    """The launch agent: the receiver copy, on 127.0.0.1 (the receiver listens nowhere else), with
    the kit folder it takes its key from, started at login and kept running."""
    return plistlib.dumps({
        "Label": RECEIVER_LABEL,
        "ProgramArguments": [RECEIVER_PYTHON, "-I", str(p["receiver"]), "--port", str(RECEIVER_PORT)],
        "EnvironmentVariables": {"ZEROE_AGENTIC_DIR": ctx["state"]},
        "RunAtLoad": True,
        "KeepAlive": True,
        "StandardOutPath": str(p["log"]),
        "StandardErrorPath": str(p["log"]),
    }, sort_keys=True)


def launchd_target():
    return "gui/%d" % os.getuid()


def agent_loaded():
    rc, _ = run(["launchctl", "print", "%s/%s" % (launchd_target(), RECEIVER_LABEL)])
    if rc is None:
        raise PartBlocked("launchctl cannot run")
    return rc == 0


def telemetry_parts(ctx):
    """[(part, status, note)], status done, to do or blocked. Reads only: changes nothing."""
    p = tele_paths(ctx)
    parts = []

    def part(name, fn):
        try:
            status, note = fn()
        except PartBlocked as e:
            status, note = "blocked", str(e)
        parts.append((name, status, note))
        return status

    key = {}

    def k():
        state, key["v"] = read_key(p["key"])
        return {"ok": ("done", "made, mode 600"), "loose": ("to do", "mode is not 600"),
                "empty": ("to do", "the file is empty"), "missing": ("to do", "to make")}[state]

    def s():
        dirs = account_dirs(ctx)
        if not key.get("v"):
            return "to do", "%d account(s), after the key" % len(dirs)
        want = telemetry_env(key["v"])
        need = sum(1 for d in dirs if settings_needed(read_settings(d)[2], want))
        if need:
            return "to do", "%d of %d account(s) to set" % (need, len(dirs))
        return "done", "set in %d account(s)" % len(dirs)

    def r():
        return ("done", "current") if same_bytes(p["receiver"], receiver_source()) else ("to do", "to copy")

    def a():
        return ("done", "in place") if same_bytes(p["plist"], plist_bytes(ctx, p)) else ("to do", "to write")

    part("key", k)
    part("settings", s)
    rs = part("receiver", r)
    ags = part("launch agent", a)

    def l():
        if not agent_loaded():
            return "to do", "to load"
        if rs != "done" or ags != "done":
            return "to do", "to load again after the change"
        return "done", "running"

    part("loaded", l)
    return parts


def telemetry_found(parts):
    return "; ".join("%s: %s (%s)" % (n, s, note) for n, s, note in parts)


def telemetry_fix(ctx):
    """Bring every part into place. (error, kind, hard) on failure, else None. hard means only the
    person can unblock it, so the step stops at once."""
    p = tele_paths(ctx)
    try:
        state, key = read_key(p["key"])
        if state in ("missing", "empty"):
            make_key(p["key"], replace=(state == "empty"))
            state, key = read_key(p["key"])
        if state == "loose":
            os.chmod(str(p["key"]), 0o600)
        if not key:
            raise PartBlocked("the receiver key could not be made")
        want = telemetry_env(key)
        for d in account_dirs(ctx):
            f, text, data = read_settings(d)
            if settings_needed(data, want):
                write_settings(f, text, data, want)
        changed = False
        src = receiver_source()
        if not same_bytes(p["receiver"], src):
            private_dir(p["receiver"].parent)
            write_file(p["receiver"], src, 0o600)
            changed = True
        pb = plist_bytes(ctx, p)
        if not same_bytes(p["plist"], pb):
            p["plist"].parent.mkdir(parents=True, exist_ok=True)
            write_file(p["plist"], pb, 0o644)
            changed = True
        loaded = agent_loaded()
    except PartBlocked as e:
        return str(e), str(e), True
    except OSError as e:
        return "a file could not be written (%s)" % (e.strerror or e.__class__.__name__), \
               "a file could not be written", False
    if loaded and changed:
        rc, out = run(["launchctl", "bootout", "%s/%s" % (launchd_target(), RECEIVER_LABEL)])
        if rc != 0:
            return "`launchctl bootout` exited %s: %s" % (rc, first_line(out)), "`launchctl` exited %s" % rc, False
        loaded = False
    if not loaded:
        for i in range(LAUNCHCTL_TRIES):   # just after a bootout, launchd may still be letting go
            rc, out = run(["launchctl", "bootstrap", launchd_target(), str(p["plist"])])
            if rc == 0:
                break
            time.sleep(1 + i)
        if rc != 0:
            return "`launchctl bootstrap` exited %s: %s" % (rc, first_line(out)), "`launchctl` exited %s" % rc, False
    return None


# ---------- the dry run

def evaluate(step, ctx, progress, recheck, done_ids):
    rec = progress["steps"].get(step["id"], {})
    row = {"id": step["id"], "title": step["title"], "stage": step["stage"]}
    person = step["fix"] == "person" or step.get("sudo")

    def out(status, found, do, you="-"):
        row.update(status=status, found=found, do=do, you=you)
        if status == "done":
            done_ids.add(step["id"])
        return row

    if step["id"] in OPTIONAL_PREFERENCES and rec.get("declined") is True:
        return out("declined", "declined by the owner on %s" % rec.get("at", "?"), "Leave this preference alone.")
    if rec.get("blocked") and not skipped(step, ctx):
        return out("blocked", rec.get("error", "failed"), "Stopped. " + stop_line(step["id"], rec),
                   "Fix the cause with me, then I run --reset %s." % step["id"])
    reason = skipped(step, ctx)
    if reason:
        return out("done", reason, "Nothing: it does not apply here.")
    waits = [n for n in step.get("needs", []) if n not in done_ids]
    if waits:
        return out("person" if person else "to do", "not checked: waits for %s" % ", ".join(waits),
                   "After %s is done." % ", ".join(waits),
                   person_text(step, None) if person else "-")
    if rec.get("done") and step["stage"] != "start" and not step.get("always") and (not recheck or step.get("markable")):
        how = "confirmed by you" if rec.get("marked") else "done"
        return out("done", "%s on %s (progress file)" % (how, rec.get("at", "?")), "Nothing: already done.")
    ok, found, extra = check(step, ctx)
    if ok:
        return out("done", found, "Nothing: already done.")
    unchanged = step["id"] != "hooks" or (extra and rec.get("fingerprint") == extra)
    if step.get("markable") and rec.get("marked") and unchanged:
        return out("done", "confirmed by you on %s" % rec.get("at", "?"), "Nothing: already done.")
    if person:
        return out("person", found, "Wait for you. " + step["why"], person_text(step, extra))
    return out("to do", found, step["why"])


def author_warning(repo):
    if not repo:
        return ""
    # git var includes per-checkout and environment overrides. Never echo the identity or stderr.
    rc, ident = run(["git", "-C", repo, "var", "GIT_AUTHOR_IDENT"], stderr=subprocess.DEVNULL)
    if rc == 0 and re.search(r"<(?:\d+\+)?[a-z0-9-]+@users\.noreply\.github\.com> \d+ [+-]\d{4}\s*$", ident, re.I):
        return ""
    return ("This kit repository is public. Check your Git author before committing. "
            "Use your GitHub no-reply address for this checkout.")


def dry_run(ctx, as_json, recheck):
    progress = load_progress()
    done_ids = set()
    rows = [evaluate(s, ctx, progress, recheck, done_ids) for s in STEPS]
    counts = {k: sum(1 for r in rows if r["status"] == k) for k in ("done", "declined", "to do", "person", "blocked")}
    ready = counts["done"] + counts["declined"] == len(rows)
    warning = author_warning(ctx["repo"])
    if as_json:
        print(json.dumps({"ready": ready, "counts": counts, "steps": rows, "warnings": [warning] if warning else [],
                          "progress_file": str(progress_path())}, indent=2))
    else:
        print("| Step | Status | What I found | What I'll do and why | What you need to do |")
        print("|---|---|---|---|---|")
        for r in rows:
            print("| %s | %s | %s | %s | %s |" % tuple(cell(r[k]) for k in ("title", "status", "found", "do", "you")))
        print()
        if warning:
            print("Warning: " + warning)
        if counts["declined"]:
            print("%d declined by the owner." % counts["declined"])
        if ready and counts["declined"]:
            print("%d done. Setup is ready." % counts["done"])
        elif ready:
            print("All %d steps are done: nothing to do." % len(rows))
        else:
            print("%d done, %d to do, %d for you, %d blocked." % (counts["done"], counts["to do"],
                                                                 counts["person"], counts["blocked"]))
            for stage, label in STAGES.items():
                ids = [r["id"] for r in rows if r["status"] == "person" and r["stage"] == stage]
                if ids:
                    print("%s: %s" % (label, ", ".join(ids)))
            for r in rows:
                if r["status"] == "blocked":
                    print(stop_line(r["id"], progress["steps"][r["id"]]))
    if counts["blocked"]:
        return 3
    return 0 if ready else 1


def cell(s):
    return str(s).replace("|", "\\|").replace("\n", " ")


# ---------- one step

def needs_met(step, ctx, progress):
    missing = []
    for n in step.get("needs", []):
        need = BY_ID[n]
        if skipped(need, ctx):
            continue
        rec = progress["steps"].get(n, {})
        if rec.get("done") and not need.get("always"):
            continue
        if not check(need, ctx)[0]:
            missing.append(n)
    return missing


def apply(step_id, ctx):
    step = BY_ID.get(step_id)
    if step is None:
        raise Refused("No step %r. Steps: %s" % (step_id, ", ".join(BY_ID)))
    progress = load_progress()
    rec = progress["steps"].get(step_id, {})
    if step_id in OPTIONAL_PREFERENCES and rec.get("declined") is True:
        print("%s: declined by the owner on %s. Use --reset to reconsider." % (step_id, rec.get("at", "?")))
        return 0
    if rec.get("blocked") and not skipped(step, ctx):
        print(stop_line(step_id, rec))
        return 3
    reason = skipped(step, ctx)
    if reason:
        print("%s: %s." % (step_id, reason))
        return 0
    missing = needs_met(step, ctx, progress)
    if missing:
        print("%s waits for %s: do that first." % (step_id, ", ".join(missing)))
        return 1
    ok, found, extra = check(step, ctx)
    if ok:
        progress["steps"][step_id] = {"done": True, "at": now()}
        save_progress(progress)
        print("%s: already done (%s)." % (step_id, found))
        return 0
    if step["fix"] == "person" or step.get("sudo"):
        tail = (" Then I record it with --mark %s." % step_id) if step.get("markable") else \
               (" Then I run --apply %s again." % step_id)
        print("%s is yours to do (%s). %s%s" % (step_id, found, person_text(step, extra), tail))
        return 1
    # error is the full text, for the screen only. kind is the short form the progress file keeps:
    # a command's name and exit code, never a path, a user name or command output (KIT-507).
    error, kind, hard = "", "", False
    if isinstance(step["fix"], dict) and step["fix"].get("telemetry"):
        error, kind, hard = telemetry_fix(ctx) or ("", "", False)
    for c in ([] if isinstance(step["fix"], dict) else fix_commands(step, ctx)):
        if "head" in c:
            ok, found = head_at_pin(c["head"])
            if not ok:
                error = "gstack is %s. Nothing in it was run. Move %s aside after checking it, then run --reset %s" % (
                    found, c["head"], step_id)
                kind = "gstack is not at the pinned commit %s" % GSTACK_COMMIT_SHORT
                break
            continue
        rc, out = run(c["argv"], cwd=c["cwd"], timeout=FIX_TIMEOUT)
        if rc != 0 and not c["optional"]:
            tail = " / ".join(l.strip() for l in out.strip().splitlines()[-3:] if l.strip())[:300]
            error = "`%s` exited %s: %s" % (" ".join(shlex.quote(a) for a in c["argv"][:4]), rc, tail or "no output")
            name = re.sub(r"[^A-Za-z0-9._-]", "", os.path.basename(c["argv"][0]))[:40] or "a command"
            kind = ("`%s` exited %s" % (name, rc)) if rc is not None else ("`%s` could not run" % name)
            break
    if not error:
        ok, found, extra = check(step, ctx)
        if ok:
            progress["steps"][step_id] = {"done": True, "at": now()}
            save_progress(progress)
            print("%s: done (%s)." % (step_id, found))
            if step.get("done_note"):
                print(step["done_note"])
            return 0
        error = "the fix ran but the check still says: %s" % found
        kind = "the fix ran but the check still fails"
    attempts = int(rec.get("attempts", 0)) + 1
    rec = {"attempts": attempts, "error": kind, "at": now()}
    if hard:
        rec.update(blocked=True, reason=kind)
    elif IT_BLOCK.search(error):
        rec.update(blocked=True, reason="IT may have blocked it (%s)" % kind)
    elif attempts >= 2:
        rec.update(blocked=True, reason="it failed twice (%s)" % kind)
    progress["steps"][step_id] = rec
    save_progress(progress)
    if rec.get("blocked"):
        print("%s: %s." % (step_id, error))
        print(stop_line(step_id, rec))
        return 3
    print("%s failed once: %s. Read the error, then run --apply %s once more." % (step_id, error, step_id))
    return 1


def mark(step_id, ctx, decline=False):
    step = BY_ID.get(step_id)
    if step is None:
        raise Refused("No step %r." % step_id)
    if decline and step_id not in OPTIONAL_PREFERENCES:
        raise Refused("Only optional Mac preferences can be declined: " + ", ".join(OPTIONAL_PREFERENCES))
    if not decline and not step.get("markable"):
        raise Refused("%s has a check that reads the Mac, so it cannot be marked done by hand. Markable: %s"
                      % (step_id, ", ".join(s["id"] for s in STEPS if s.get("markable"))))
    progress = load_progress()
    if not decline and progress["steps"].get(step_id, {}).get("declined"):
        raise Refused("Use --reset %s before changing the owner's choice." % step_id)
    rec = {"declined": True, "at": now()} if decline else {"done": True, "marked": True, "at": now()}
    if step_id == "hooks":
        ok, found, extra = check(step, ctx)
        if not extra:
            raise Refused("The hook check failed. Check the list before recording approval.")
        rec["fingerprint"] = extra
    progress["steps"][step_id] = rec
    save_progress(progress)
    print("%s: declined by the owner on %s." % (step_id, rec["at"]) if decline else
          "%s: recorded as confirmed by you." % step_id)
    return 0


def reset(step_id):
    if step_id not in BY_ID:
        raise Refused("No step %r." % step_id)
    progress = load_progress()
    if progress["steps"].pop(step_id, None) is not None:
        save_progress(progress)
    print("%s: forgotten; the next run checks it again." % step_id)
    return 0


def list_steps(as_json):
    rows = []
    for s in STEPS:
        c = s["check"]
        if "cmd" in c:
            how = " ".join(c["cmd"])
        elif "maccheck" in c:
            how = "the /zeroe-start Mac check, row %s" % c["maccheck"]
        elif "telemetry" in c:
            how = "the receiver key, each account's settings.json, the receiver copy, the launch agent, launchctl print"
        else:
            how = next("%s %s" % (k, " or ".join(v) if isinstance(v, list) else v) for k, v in c.items()
                       if k in ("file", "exists", "glob", "private_dir", "none"))
        fix = "person" if s["fix"] == "person" else (
            "make the key, merge the settings (backup first), copy the receiver, write the launch agent, "
            "launchctl bootstrap") if isinstance(s["fix"], dict) else "; ".join(
            ("check %s is at commit %s" % (c["head"], GSTACK_COMMIT_SHORT)) if isinstance(c, dict) and "head" in c
            else " ".join((c if isinstance(c, dict) else {"argv": c})["argv"]) for c in s["fix"])
        rows.append({"id": s["id"], "stage": s["stage"], "checks": s["checks"], "check": how,
                     "fix": fix, "sudo": bool(s.get("sudo"))})
    if as_json:
        print(json.dumps(rows, indent=2))
    else:
        print("| Step | Stage | What it checks | Check | Fix | sudo |")
        print("|---|---|---|---|---|---|")
        for r in rows:
            print("| %s | %s | %s | `%s` | %s | %s |" % (r["id"], r["stage"], cell(r["checks"]), cell(r["check"]),
                                                         cell(r["fix"]), "yes" if r["sudo"] else "no"))
    return 0


USAGE = ("usage: 2026-12-13-setup-mac.py [--dry-run] [--starter] [--json] [--recheck] [--repo <folder>]\n"
         "       2026-12-13-setup-mac.py --apply <step id> [--repo <folder>]\n"
         "       2026-12-13-setup-mac.py --codex-kit <Orca Codex home> [--codex-source <owner/repo>]\n"
         "       2026-12-13-setup-mac.py --mark <step id> | --decline <step id> | --reset <step id> | --list [--json]")


def main(argv):
    starter = False
    mode, target, as_json, recheck, repo = "dry-run", None, False, False, None
    codex_source = None
    dry_requested = "--dry-run" in argv
    i = 0
    try:
        while i < len(argv):
            a = argv[i]
            if a == "--dry-run":
                pass
            elif a in ("--apply", "--mark", "--decline", "--reset", "--repo", "--codex-kit", "--codex-source"):
                if i + 1 >= len(argv):
                    raise Refused(USAGE)
                if a == "--repo":
                    repo = argv[i + 1]
                elif a == "--codex-source" and codex_source is None:
                    codex_source = argv[i + 1]
                else:
                    if mode != "dry-run":
                        raise Refused(USAGE)
                    mode, target = a[2:], argv[i + 1]
                i += 1
            elif a == "--list":
                if mode != "dry-run":
                    raise Refused(USAGE)
                mode = "list"
            elif a == "--json":
                as_json = True
            elif a == "--starter":
                starter = True
            elif a == "--recheck":
                recheck = True
            elif a in ("-h", "--help"):
                print(USAGE)
                return 0
            else:
                raise Refused(USAGE)
            i += 1
        if codex_source is not None and mode != "codex-kit":
            raise Refused(USAGE)
        if mode == "codex-kit" and (dry_requested or starter or as_json or recheck or repo is not None):
            raise Refused(USAGE)
        if mode == "list":
            return list_steps(as_json)
        if mode == "reset":
            return reset(target)
        ctx = context(repo)
        ctx["starter"] = "yes" if starter else ""
        if mode == "codex-kit":
            return install_codex_kit(target, ctx, codex_source)
        if mode == "apply":
            return apply(target, ctx)
        if mode in ("mark", "decline"):
            if mode == "decline" and (dry_requested or as_json or recheck):
                raise Refused(USAGE)
            return mark(target, ctx, decline=mode == "decline")
        return dry_run(ctx, as_json, recheck)
    except Refused as e:
        print(str(e), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
