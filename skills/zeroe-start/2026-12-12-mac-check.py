#!/usr/bin/env python3
"""The Mac check for /zeroe-start, step 2 (decision 89). Read-only: it changes nothing.

Check the tools on PATH, their kit installs, Orca, GitHub and git.

Usage (Python standard library only, run it with python3 -I):
  2026-12-12-mac-check.py           a Markdown table
  2026-12-12-mac-check.py --json    {"ready": bool, "checks": [{"name", "status", "found", "fix"}]}
Exit 0 when every row is ready, 1 when one or more is missing, 2 on a usage error.
"""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

KIT_KEY = "zeroe-agentic@zeroe"
TIMEOUT = 15


def run(argv, full=False):
    """(exit code, first line of output), or (None, "") when it cannot run."""
    try:
        p = subprocess.run(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL if full else subprocess.STDOUT, timeout=TIMEOUT, check=False)
    except (OSError, subprocess.SubprocessError):
        return None, ""
    if full:
        return p.returncode, p.stdout.decode("utf-8", "replace")
    out = p.stdout.decode("utf-8", "replace").strip().splitlines()
    return p.returncode, (out[0][:120] if out else "")


def row(name, ok, found, fix):
    return {"name": name, "status": "ready" if ok else "missing", "found": found,
            "fix": "" if ok else fix}


def check_claude():
    fix = "Install Claude Code (https://code.claude.com/docs), then open a new terminal"
    path = shutil.which("claude")
    if not path:
        return row("Claude Code", False, "not found", fix)
    rc, line = run([path, "--version"])
    return row("Claude Code", rc == 0, line or "does not run", fix)


def check_kit():
    fix = ("Use the kit's GitHub owner/repo in Claude Code: `/plugin marketplace add owner/repo`, then "
           "`/plugin install zeroe-agentic@zeroe`, then restart Claude Code")
    conf = os.environ.get("CLAUDE_CONFIG_DIR") or str(Path(os.path.expanduser("~")) / ".claude")
    f = Path(conf) / "plugins" / "installed_plugins.json"
    try:
        data = json.loads(f.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, ValueError):
        return row("The kit", False, "not installed", fix)
    entries = data.get("plugins", {}).get(KIT_KEY) if isinstance(data, dict) else None
    if isinstance(entries, dict):
        entries = [entries]
    if not isinstance(entries, list) or not entries or not isinstance(entries[0], dict):
        return row("The kit", False, "not installed", fix)
    e = entries[0]
    version = str(e.get("version") or e.get("gitCommitSha") or "unknown")[:40]
    updated = str(e.get("lastUpdated") or "")[:10]
    found = "version %s" % version + (", updated %s" % updated if updated else "")
    return row("The kit", True, found, fix)


def check_orca():
    fix = "Install the Orca app, then switch on its `orca` command from Orca's settings"
    return row("Orca", bool(shutil.which("orca")), "the orca command is there" if shutil.which("orca") else "not found", fix)


def check_github():
    gh = shutil.which("gh")
    if not gh:
        return row("GitHub sign-in", False, "the gh command is not found",
                   "Install GitHub's command line tool (`brew install gh`), then `gh auth login`")
    rc, _ = run([gh, "auth", "status"])
    return row("GitHub sign-in", rc == 0, "signed in" if rc == 0 else "not signed in",
               "Sign in yourself: `gh auth login` in a terminal (a browser sign-in only you can do)")


def check_git():
    fix = "Install git: `xcode-select --install` (a macOS prompt you click through)"
    git = shutil.which("git")
    if not git:
        return row("git", False, "not found", fix)
    rc, line = run([git, "--version"])
    return row("git", rc == 0, line or "does not run", fix)


def codex_kit():
    fix = ("Finish or close all Codex sessions. Run `codex plugin marketplace add owner/repo` only if zeroe "
           "is missing, then `codex plugin add zeroe-agentic@zeroe`. Open one new session. At Hooks need review, "
           "read the list and choose Trust all and continue if you trust every hook")
    rc, raw = run(["codex", "plugin", "list", "--marketplace", "zeroe", "--json"], full=True)
    try:
        data = json.loads(raw) if rc == 0 else []
    except ValueError:
        data = []

    # Codex CLI plugin_cmd.rs, JsonPluginListOutput. Older builds list plugins by marketplace.
    installed_list = isinstance(data, dict) and "installed" in data
    plugins = data.get("installed", data.get("plugins", [])) if isinstance(data, dict) else data
    for plugin in plugins if isinstance(plugins, list) else []:
        if not isinstance(plugin, dict):
            continue
        if plugin.get("pluginId", plugin.get("id", plugin.get("name"))) not in (KIT_KEY, "zeroe-agentic"):
            continue
        if plugin.get("installed", installed_list) is True and plugin.get("enabled") is True:
            version = plugin.get("installedVersion") or plugin.get("version") or "local"
            if version == "local":
                version += " (commit unknown)"
            return row("Codex kit", True, "version %s" % version, fix)
    return row("Codex kit", False, "not installed, disabled or unreadable", fix)


def checks():
    rows = []
    if shutil.which("codex"):
        rc, line = run(["codex", "--version"])
        rows += [row("Codex", rc == 0, line or "does not run", "Check `codex --version`"), codex_kit()]
    if shutil.which("claude"):
        rows += [check_claude(), check_kit()]
    if not rows:
        rows.append(row("Agent", False, "none found", "Install Codex CLI or Claude Code and reopen the terminal"))
    rows += [check_orca(), check_github(), check_git()]
    return {"ready": all(r["status"] == "ready" for r in rows), "checks": rows}


def cell(s):
    return s.replace("|", "\\|")


def table(result):
    lines = ["| Check | Status | What I found | Fix |", "|---|---|---|---|"]
    for r in result["checks"]:
        lines.append("| %s | %s | %s | %s |" % (r["name"], r["status"], cell(r["found"]), cell(r["fix"]) or "-"))
    return "\n".join(lines)


def main(argv):
    if argv not in ([], ["--json"]):
        print("usage: 2026-12-12-mac-check.py [--json]", file=sys.stderr)
        return 2
    result = checks()
    print(json.dumps(result, indent=2) if argv else table(result))
    return 0 if result["ready"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
