#!/usr/bin/env python3
"""Preview and, with permission, refresh the installed Zeroe kits and bot instructions."""
import argparse
import hashlib
import json
import os
import re
import runpy
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
setup = SimpleNamespace(**runpy.run_path(str(HERE / "2026-12-13-setup-mac.py")))
usage = runpy.run_path(str(setup.USAGE_PY))
Refused = setup.Refused
PLUGIN = setup.CODEX_PLUGIN
ERRORS = (Refused, OSError, ValueError, TypeError, KeyError, AttributeError, RuntimeError)
SHA = re.compile(r"[0-9a-f]{12,40}")


def git(*args, cwd=None):
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_OPTIONAL_LOCKS="0")
    rc, out = setup.run(["git", *args], env=env, cwd=cwd, stderr=subprocess.DEVNULL)
    if rc != 0:
        raise Refused("Could not read the kit's Git history. Check Git and repository access.")
    return out.strip()


def revision(root):
    if (root / ".git").is_dir():
        return git("rev-parse", "--verify", "HEAD", cwd=root)
    return ""


def digest(root):
    """Compare local copies including uncommitted files. Ignore tool housekeeping."""
    h = hashlib.sha256()
    for folder, dirs, files in os.walk(root, onerror=raise_error):
        dirs[:] = sorted(d for d in dirs if d not in (".git", "__pycache__"))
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
                h.update(hashlib.sha256(path.read_bytes()).digest())
    return h.hexdigest()


def raise_error(error):
    raise error


@dataclass
class Kit:
    tool: str
    home: Path
    root: Path
    source: str
    branch: str = ""
    version: str = ""
    local: bool = False

    def __post_init__(self):
        if self.root.is_symlink() or not self.root.is_dir():
            raise Refused("Cannot find a safe installed kit folder.")
        if self.local:
            folder = Path(self.source)
            if not folder.is_absolute() or not (folder / ".claude-plugin/marketplace.json").is_file():
                raise Refused("Cannot read the configured local kit folder.")
            self.version = digest(self.root)
            return
        if not re.fullmatch(r"[\w.][\w.-]*/[\w.][\w.-]*", self.source, re.ASCII) or any(
                p in (".", "..") for p in self.source.split("/")) or self.branch not in ("main", "prod"):
            raise Refused("Check the configured GitHub repository and branch. Only main and prod are supported.")
        if not SHA.fullmatch(self.version):
            raise Refused("The installed kit commit is unknown. Check the marketplace and installed copy.")

    def label(self):
        return ("local " if self.local else "") + self.version[:12]


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def claude_kit(home):
    base = home / "plugins"
    installed = base / "installed_plugins.json"
    if not installed.exists():
        return
    entries = read_json(installed)["plugins"].get(PLUGIN)
    if not entries:
        return
    entry, = entries if isinstance(entries, list) else [entries]
    if entry.get("scope", "user") != "user":
        raise Refused("Only a user installation can be updated here.")
    source = read_json(base / "known_marketplaces.json")["zeroe"]["source"]
    cache = base / "cache/zeroe/zeroe-agentic"
    root = Path(entry.get("installPath") or cache / entry["version"])
    if root.parent.resolve() != cache.resolve() or root.name in (".", ".."):
        raise Refused("Unexpected Claude kit folder.")
    if source["source"] == "directory":
        return Kit("Claude", home, root, source["path"], local=True)
    if source["source"] != "github":
        raise Refused("Check the Claude marketplace source. Expected GitHub or a local folder.")
    return Kit("Claude", home, root, source["repo"], source.get("ref") or "main",
               entry.get("gitCommitSha") or entry["version"])


def codex_source(config):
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
                if key.strip() in ("source", "ref", "source_type", "enabled"):
                    table[key.strip()] = value.strip()
        if tables.get('[plugins."%s"]' % PLUGIN, {}).get("enabled") != "true":
            return
        return {k: json.loads(v) for k, v in tables["[marketplaces.zeroe]"].items()}
    data = tomllib.loads(text)
    if data.get("plugins", {}).get(PLUGIN, {}).get("enabled") is True:
        return data["marketplaces"]["zeroe"]


def codex_kit(home):
    config = home / "config.toml"
    if not config.exists():
        return
    source = codex_source(config)
    if not source:
        return
    root = setup.codex_store_paths(home)[2] / "local"
    if source["source_type"] == "local":
        return Kit("Codex", home, root, source["source"], local=True)
    match = re.fullmatch(r"(?:https://github\.com/|git@github\.com:)(.+?)(?:\.git)?", source["source"])
    if source["source_type"] != "git" or not match:
        raise Refused("Expected a GitHub or local Zeroe marketplace.")
    return Kit("Codex", home, root, match[1], source.get("ref") or "main", revision(root))


def find_codex():
    explicit = os.environ.get("CODEX_HOME")
    if explicit:
        home = Path(explicit)
        if not home.is_absolute() or home.is_symlink():
            raise Refused("CODEX_HOME must name an absolute account folder.")
        return codex_kit(home.resolve())
    standard = codex_kit(Path.home().resolve() / ".codex")
    if standard:
        return standard
    accounts = Path.home().resolve() / usage["ORCA_CODEX_ACCOUNTS"]
    kits = []
    for path in sorted(accounts.glob("*/home")):
        home, _ = usage["orca_codex_home"](str(path))
        kit = home and codex_kit(home)
        if kit:
            kits.append(kit)
    if len({(k.root, k.source, k.branch) for k in kits}) > 1:
        raise Refused("Several Codex accounts have different kits. Start from the intended account with CODEX_HOME.")
    return kits[0] if kits else None


def release(repo):
    url = "https://github.com/%s.git" % repo
    refs = git("ls-remote", "--heads", url, "refs/heads/main", "refs/heads/prod")
    heads = {line.split()[1].split("/")[-1]: line.split()[0] for line in refs.splitlines()}
    branch = "prod" if "prod" in heads else "main"
    if not re.fullmatch("[a-f0-9]{40}", heads.get(branch, "")):
        raise Refused("No release branch found. Check the kit repository.")
    return branch, heads[branch]


@dataclass
class Change:
    kit: Kit
    branch: str
    target: str

    @property
    def move(self):
        return self.kit.branch != self.branch

    @property
    def different(self):
        return not self.target.startswith(self.kit.version)


def compare(kit, releases):
    if kit.local:
        return Change(kit, "", digest(Path(kit.source)))
    if kit.source not in releases:
        releases[kit.source] = release(kit.source)
    return Change(kit, *releases[kit.source])


@lru_cache(maxsize=8)
def history(source, local, old, new):
    """An older prod can be a valid switch, but must not be advertised as a newer release."""
    with tempfile.TemporaryDirectory() as tmp:
        if local:
            repo = Path(source)
            if not old or not new or old == new:
                return True, []
        else:
            repo = Path(tmp)
            git("clone", "--quiet", "--bare", "--filter=tree:0", "https://github.com/%s.git" % source, str(repo))
        log = git("log", "--reverse", "--format=%s%x00%b%x00", old + ".." + new, cwd=repo)
    return bool(log) or local, titles(log)


def changes_since(change):
    kit = change.kit
    try:
        old = revision(kit.root) if kit.local else kit.version
        new = revision(Path(kit.source)) if kit.local else change.target
        return history(kit.source, kit.local, old, new)
    except Refused:
        return None, []


def titles(log):
    """GitHub uses the subject for a squash and the first body line for a merge commit."""
    words = log.split("\0")
    result = []
    for subject, body in zip(words[::2], words[1::2]):
        subject = subject.strip()
        match = re.match(r"Merge pull request #(\d+)\b", subject)
        if match and body.strip():
            title = body.strip().splitlines()[0] + " (#%s)" % match[1]
        elif re.search(r"\(#\d+\)$", subject):
            title = subject
        else:
            continue
        title = re.sub(r"^(?:Session \d+|[a-z]+(?:\([^)]*\))?):\s+", "", title)
        result.append(setup.CONTROL.sub(" ", title))
    return result


def open_sessions():
    rc, out = setup.run(["ps", "-U", str(os.getuid()), "-o", "pid=,comm="])
    if rc != 0:
        raise Refused("Cannot check for open Codex sessions. Check that ps works and try again.")
    return [line.split()[0] for line in out.splitlines() if re.search(r"(?:\s|/)codex$", line, re.I)]


def terminal_command():
    args = []
    for name in ("CODEX_HOME", "CLAUDE_CONFIG_DIR"):
        if os.environ.get(name):
            args.append(name + "=" + shlex.quote(os.environ[name]))
    return " ".join(args + ["python3", "-I", shlex.quote(str(Path(__file__).resolve()))])


def stop_for_sessions(changes):
    inside = os.environ.get("CODEX_THREAD_ID")
    if not inside and not any(c.kit.tool == "Codex" for c in changes):
        return False
    sessions = open_sessions()
    if not inside and not sessions:
        return False
    print("Finish or close all Codex sessions across accounts before updating%s." %
          (" (processes %s)" % ", ".join(sessions) if sessions else ""))
    print("Updating can lock out an open session. Then run this in Terminal:")
    print(terminal_command())
    return True


def verify(change):
    kit = change.kit
    after = (claude_kit if kit.tool == "Claude" else codex_kit)(kit.home)
    if (not after or after.source != kit.source or after.branch != change.branch
            or not change.target.startswith(after.version)):
        raise Refused("The installed copy does not match the preview. Check the source and try again.")
    return after


def switch_claude(path, key, change):
    # Removing a Claude marketplace also uninstalls its plugins and can delete user data.
    if not path.exists():
        return
    data = read_json(path)
    entry = data if not key else data.get(key, {})
    if "zeroe" not in entry:
        return
    source = entry["zeroe"]["source"]
    if source.get("source") != "github" or source.get("repo") != change.kit.source:
        raise Refused("Claude settings disagree about the kit source.")
    source["ref"] = change.branch
    setup.write_file(path, (json.dumps(data, indent=2) + "\n").encode(), stat.S_IMODE(path.stat().st_mode))


def apply_claude(change):
    kit = change.kit
    base = kit.home / "plugins"
    settings = kit.home / "settings.json"
    known = base / "known_marketplaces.json"
    files = [known, base / "installed_plugins.json", settings]
    catalog = base / "marketplaces/zeroe"
    paths = [kit.root.parent] if kit.local else [kit.root.parent, catalog]
    if any(p.resolve() != base.resolve() / p.relative_to(base) for p in paths) or base.is_symlink():
        raise Refused("The Claude kit folders must not be links.")
    with setup.kit_install_lock(base), tempfile.TemporaryDirectory(dir=base) as tmp:
        scratch = Path(tmp)

        def plugin(*args):
            rc, _ = setup.run(["claude", "plugin", *args], cwd=tmp, timeout=setup.FIX_TIMEOUT,
                              env=dict(os.environ, CLAUDE_CONFIG_DIR=str(kit.home), DISABLE_AUTOUPDATER="1"))
            if rc != 0:
                raise Refused("Claude plugin %s failed. Check Claude Code and marketplace access." % args[0])

        with setup.kit_backup([(p, scratch) for p in paths], files, scratch):
            if change.move:
                switch_claude(settings, "extraKnownMarketplaces", change)
                switch_claude(known, None, change)
            if kit.local:
                # A local edit may have the same commit. Force a fresh copy without uninstalling.
                kit.root.rename(scratch / "old-local")
                plugin("install", PLUGIN)
            else:
                plugin("marketplace", "update", "zeroe")
                plugin("update", PLUGIN)
            return verify(change)


def apply_codex(change):
    kit = change.kit
    binary = usage["codex_paths"](runtime_override=False)["binary"] or shutil.which("codex")
    if not binary:
        raise Refused("Cannot find the Codex command.")
    requested = (kit.source, change.branch) if change.move else None
    return setup.refresh_codex_kit(binary, kit.home, requested, {}, usage, move=change.move,
                                   verify=lambda: verify(change))


def bot_install(kit, preview=False):
    if not shutil.which("orca"):
        return None, "Orca is unavailable. No bot instructions changed."
    script = kit.root / "skills/setup-mac/2026-12-14-bots.py"
    command = [sys.executable, "-I", str(script), "install", "--shared"]
    rc, out = setup.run(command + (["--dry-run"] if preview else []))
    if rc == 3 and out.startswith("REFUSED: Orca did not answer"):
        return None, out.strip()
    return rc == 0 and not re.search(r"^(left|skip):", out, re.M), out.strip()


def preview(changes):
    shown = set()
    for change in changes:
        kit = change.kit
        if not change.different and not change.move:
            print("%s kit %s is current." % (kit.tool, kit.label()))
            continue
        print("%s kit %s → %s %s" % (kit.tool, kit.label(), change.branch or "local", change.target[:12]))
        if kit.local:
            print("Keep the local folder and copy its changes from %s." % kit.source)
        if change.move:
            print("%s uses %s. Switch its zeroe marketplace to %s on %s, then reinstall and verify the kit." %
                  (kit.tool, kit.branch, change.branch, kit.source))
            if change.branch == "prod":
                print("prod now holds the owner's releases. It can omit unreleased changes from main.")
            else:
                print("There is no prod branch. The current source is main.")
        if change.different:
            newer, notes = changes_since(change)
            if newer is False:
                print("This release is older than your installed kit. Switching will take it back to that release.")
            elif not notes:
                print("The copies differ. No merged pull request titles could be verified.")
            for note in notes:
                if note not in shown:
                    print("- " + note)
                    shown.add(note)
    print("Back up and refresh the changed kits, then refresh existing bots' kit instructions.")


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", action="store_true", help="preview only")
    group.add_argument("--hint", action="store_true", help="one line for the welcome check")
    group.add_argument("--approve", help="apply only the preview the person agreed to")
    args = parser.parse_args(argv)
    changes, releases = [], {}
    failed = False
    for name, find in [("Claude", lambda: claude_kit(Path(setup.context(None)["claude_dir"]))),
                       ("Codex", find_codex)]:
        kit = None
        try:
            kit = find()
            if kit:
                changes.append(compare(kit, releases))
        except ERRORS as exc:
            failed = True
            if not args.hint:
                label = "%s kit %s" % (name, kit.label()) if kit else name
                print("%s could not be checked. %s" % (label, exc))
    if args.hint:
        if any(c.different and (c.kit.local or changes_since(c)[0]) for c in changes):
            print("A kit update is available. Use setup-mac update.")
        return 0
    todo = [c for c in changes if c.different or c.move]
    # A previous tool update may have finished while Orca was offline. Repair
    # the bots independently, using the same source preference as a full update.
    repair = None
    bot_plan = ""
    if changes and not todo and not failed:
        kit = changes[0].kit
        ok, bot_plan = bot_install(kit, preview=True)
        if ok is None and args.check:
            print("Orca is unavailable, so the bots were not checked. Open Orca and check again.")
        elif re.search(r"^would (write|update):", bot_plan, re.M):
            repair = kit
        elif not ok:
            print(bot_plan)
            return 1
    if not todo and not repair:
        if changes:
            print("Up to date. " + ", ".join("%s %s" % (c.kit.tool, c.kit.label()) for c in changes))
        elif not failed:
            print("No installed kit found. Use setup-mac first.")
        return int(failed)
    if repair:
        print("Only the bot instructions need a refresh.")
        print(bot_plan)
    else:
        preview(changes)
        if args.check:
            print("The bots were not checked. Open Orca before applying the kit changes.")
    approval = hashlib.sha256(repr((todo, repair, bot_plan)).encode()).hexdigest()[:16]
    if todo and stop_for_sessions(todo):
        return 0 if args.check else 1
    if args.check:
        print("Preview ID " + approval)
        return int(failed)
    if args.approve:
        if args.approve != approval:
            raise Refused("The preview changed. Review the new versions before agreeing again.")
    else:
        print("Apply these changes? Type yes to continue.", flush=True)
        if sys.stdin.readline().strip().lower() != "yes":
            print("Nothing changed.")
            return 0
    done = {}
    for change in todo:
        kit = change.kit
        try:
            if stop_for_sessions(todo):
                failed = True
                break
            after = (apply_codex if kit.tool == "Codex" else apply_claude)(change)
            done[kit.tool] = after
            print("%s updated to %s." % (kit.tool, after.label()))
        except ERRORS as exc:
            failed = True
            print("%s failed. %s" % (kit.tool, exc))
            try:
                current = (claude_kit if kit.tool == "Claude" else codex_kit)(kit.home)
                print("Previous %s kit in place." % kit.tool if current == kit else
                      "Could not verify rollback. Check the %s kit." % kit.tool)
            except ERRORS:
                print("Could not verify rollback. Check the %s kit." % kit.tool)
    if done or repair:
        ok, report = bot_install(repair or done.get("Claude") or done["Codex"])
        print(report)
        if not ok:
            print("Check the bot instructions above and retry setup-mac update.")
            failed = True
    if "Claude" in done:
        print("Restart Claude Code with `claude --dangerously-skip-permissions`.")
    if "Codex" in done:
        print("Open one new Codex session with `codex --dangerously-bypass-approvals-and-sandbox`.")
        # Codex fingerprints the installed plugin bundle, including changes outside hooks/.
        print('After every Codex kit update, at "Hooks need review", read the list and choose '
              '"Trust all and continue" only if you trust every hook.')
    return int(failed)


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except ERRORS as error:
        sys.exit(str(error))
