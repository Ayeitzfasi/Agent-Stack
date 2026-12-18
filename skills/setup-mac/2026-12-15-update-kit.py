#!/usr/bin/env python3
"""Preview and, with permission, refresh the installed Zeroe kits. Leave bots unchanged."""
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
CLAUDE_CACHE = Path("cache/zeroe/zeroe-agentic")
ERRORS = (Refused, OSError, ValueError, TypeError, KeyError, AttributeError, RuntimeError)
SHA = re.compile(r"[0-9a-f]{12,40}")


git, revision, digest = setup.git, setup.revision, setup.digest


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
        if (self.tool == "Codex" and not self.root.is_symlink()
                and (not self.root.exists() or self.root.is_dir() and not self.local and not self.version)):
            # An enabled account can outlive the shared cache. Never claim a matching revision.
            self.version = "missing"
            return
        if self.root.is_symlink() or not self.root.is_dir():
            raise Refused("Cannot find a safe installed kit folder.")
        if self.local:
            folder = Path(self.source)
            if not folder.is_absolute() or not (folder / ".claude-plugin/marketplace.json").is_file():
                raise Refused("Cannot read the configured local kit folder.")
            self.version = digest(self.root, package=self.tool == "Codex")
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


def claude_plugins(home):
    """Only the profile's plugins entry may redirect to the shared store."""
    if not home.is_absolute() or ".." in home.parts or home.resolve() != home:
        raise Refused("Use an absolute Claude home without links.")
    base = home / "plugins"
    if not base.is_symlink():
        return base
    shared = Path.home().resolve() / ".claude/plugins"
    target = Path(os.readlink(base))
    # Checking only the final destination would also accept a chain of links.
    if (target not in (shared, Path(os.path.relpath(shared, home)))
            or shared.parent.is_symlink() or shared.is_symlink() or not shared.is_dir()):
        raise Refused("The Claude plugins link must point directly to your main Claude plugins folder.")
    return shared


def claude_kit(home):
    base = claude_plugins(home)
    installed = base / "installed_plugins.json"
    known = base / "known_marketplaces.json"
    if installed.is_symlink() or known.is_symlink():
        raise Refused("The Claude plugin records must not be links.")
    if not installed.exists():
        return
    entries = read_json(installed)["plugins"].get(PLUGIN)
    if not entries:
        return
    entry, = entries if isinstance(entries, list) else [entries]
    if entry.get("scope", "user") != "user":
        raise Refused("Only a user installation can be updated here.")
    source = read_json(known)["zeroe"]["source"]
    cache = base / CLAUDE_CACHE
    root = Path(entry.get("installPath") or cache / entry["version"])
    # Claude may have recorded the other spelling, even outside an Orca terminal.
    suffix = Path("plugins") / CLAUDE_CACHE
    if (not root.is_absolute() or root.name == ".." or root.parent.parts[-len(suffix.parts):] != suffix.parts
            or claude_plugins(root.parents[len(suffix.parts)]) != base):
        raise Refused("Unexpected Claude kit folder.")
    if cache.resolve() != cache:
        raise Refused("The Claude kit cache must not contain links.")
    root = cache / root.name
    if source["source"] == "directory":
        return Kit("Claude", home, root, source["path"], local=True)
    if source["source"] != "github":
        raise Refused("Check the Claude marketplace source. Expected GitHub or a local folder.")
    return Kit("Claude", home, root, source["repo"], source.get("ref") or "main",
               entry.get("gitCommitSha") or entry["version"])


def codex_kit(home):
    config = home / "config.toml"
    identity = setup.codex_identity(config)
    if not identity:
        return
    repo, branch = identity
    root = setup.codex_store_paths(home)[2] / "local"
    if root.is_symlink():
        raise Refused("Unexpected kit cache link.")
    return Kit("Codex", home, root, repo, branch, revision(root) if branch else "", local=not branch)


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
    repair: bool = False

    @property
    def move(self):
        return self.kit.branch != self.branch

    @property
    def different(self):
        return self.repair or not self.target.startswith(self.kit.version)


def compare(kit, releases):
    repair = False
    if kit.tool == "Codex":
        try:
            source = setup.codex_git_source(kit.home / "config.toml", (kit.source, kit.branch))
            setup.codex_cache(kit.root.parent, git_source=source)
        except (Refused, FileNotFoundError):
            repair = True
    if kit.local:
        return Change(kit, "", digest(Path(kit.source), package=kit.tool == "Codex"), repair)
    if kit.source not in releases:
        releases[kit.source] = release(kit.source)
    return Change(kit, *releases[kit.source], repair)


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
    if not setup.codex_busy():
        return False
    print("Finish or close all Codex sessions across accounts before updating.")
    print("Updating can lock out an open session. Then run this in Terminal:")
    print(terminal_command())
    return True


def verify(change):
    kit = change.kit
    after = (claude_kit if kit.tool == "Claude" else codex_kit)(kit.home)
    if (not after or after.source != kit.source or after.branch != change.branch or after.local != kit.local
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


def check_claude_tree(folder):
    # Check all entries, including dangling links and links inside older versions.
    with os.scandir(folder) as entries:
        for entry in entries:
            if entry.is_symlink():
                raise Refused("The Claude kit folders must not contain links.")
            if entry.is_dir(follow_symlinks=False):
                check_claude_tree(entry.path)


def apply_claude(change):
    kit = change.kit

    def checked_base():
        # The store lock does not pin the profile link used by the Claude CLI.
        folder = claude_plugins(kit.home)
        if kit.root.parent != folder / CLAUDE_CACHE:
            raise Refused("The Claude plugins folder changed. Review the update again.")
        return folder

    base = checked_base()
    settings = kit.home / "settings.json"
    known = base / "known_marketplaces.json"
    files = [known, base / "installed_plugins.json", settings]
    catalog = base / "marketplaces/zeroe"
    paths = [kit.root.parent] if kit.local else [kit.root.parent, catalog]
    with setup.kit_install_lock(base), tempfile.TemporaryDirectory(dir=base) as tmp:
        check_claude_tree(base)
        scratch = Path(tmp)

        def plugin(*args):
            checked_base()
            rc, _ = setup.run(["claude", "plugin", *args], cwd=tmp, timeout=setup.FIX_TIMEOUT,
                              env=dict(os.environ, CLAUDE_CONFIG_DIR=str(kit.home), DISABLE_AUTOUPDATER="1"))
            if rc != 0:
                raise Refused("Claude plugin %s failed. Check Claude Code and marketplace access." % args[0])
            check_claude_tree(checked_base())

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


def preview(changes):
    shown = set()
    for change in changes:
        kit = change.kit
        if not change.different and not change.move:
            print("%s kit %s is current." % (kit.tool, kit.label()))
            continue
        print("%s kit %s → %s %s" % (kit.tool, kit.label(), change.branch or "local", change.target[:12]))
        if change.repair:
            print("Repair the legacy or stale Codex cache. Replace all Zeroe kit versions from the verified "
                  "source, even at the same revision. Expect skills only, with no Zeroe hooks.")
        if kit.local:
            print("Keep the local folder and copy its changes from %s." % kit.source)
        if change.move:
            print("%s uses %s. Switch its zeroe marketplace to %s on %s, then reinstall and verify the kit." %
                  (kit.tool, kit.branch, change.branch, kit.source))
            if change.branch == "prod":
                print("prod now holds the owner's releases. It can omit unreleased changes from main.")
            else:
                print("There is no prod branch. The current source is main.")
        if kit.version != "missing" and change.target != kit.version and change.different:
            newer, notes = changes_since(change)
            if newer is False:
                print("This release is older than your installed kit. Switching will take it back to that release.")
            elif not notes:
                print("The copies differ. No merged pull request titles could be verified.")
            for note in notes:
                if note not in shown:
                    print("- " + note)
                    shown.add(note)
    print("Back up and refresh the changed kits. Bots and trust stay unchanged.")


def listed_stop(row):
    """One hooks/list data row. Never open a path supplied as evidence."""
    hooks = [h for h in row["hooks"] if h.get("pluginId") == PLUGIN]
    expected = ["sessionEnd", "sessionStart", "sessionStart", "stop"]
    if (row["errors"] != [] or row["warnings"] != [] or not row["cwd"].startswith("/")
            or sorted(h["eventName"] for h in hooks) != expected):
        raise ValueError()
    stop, = (h for h in hooks if h["eventName"] == "stop")
    path = stop["sourcePath"]
    if not path.startswith("/") or not path.endswith("/hooks/hooks.json") or type(stop["displayOrder"]) is not int:
        raise ValueError()
    if any(h["source"] != "plugin" or h["sourcePath"] != path or h["enabled"] is not True
           or h["handlerType"] != "command" for h in hooks):
        raise ValueError()
    if any(h["trustStatus"] in ("modified", "untrusted") for h in hooks):
        raise Refused("Discovery reports a Zeroe approval gap. Verify the source before owner review.")
    if any(h["trustStatus"] != "trusted" or not re.fullmatch(
            r"sha256:[0-9a-f]{64}/sha256:[0-9a-f]{64}", h["currentHash"]) for h in hooks):
        raise ValueError()
    if (len({h["currentHash"].split("/")[1] for h in hooks}) != 1
            or len({h["currentHash"] for h in hooks}) != len(hooks)):
        raise ValueError()
    return path, stop["displayOrder"], row["cwd"], sorted((h["eventName"], h["currentHash"]) for h in hooks)


def check_stop():
    """Classify supplied app-server evidence offline. A live listing can migrate legacy trust."""
    try:
        raw = sys.stdin.buffer.read(65537)
        if len(raw) > 65536:
            raise ValueError()
        evidence = json.loads(raw)
        before = listed_stop(evidence["before"])
        print("Discovery reported four enabled, trusted Zeroe hooks.")
        hook, turn = evidence["hook"], evidence["turn"]
        h, t = hook["params"], turn["params"]
        run = h["run"]
        if (hook["method"] != "hook/completed" or turn["method"] != "turn/completed"
                or not all(isinstance(h[k], str) and h[k].strip() for k in ("threadId", "turnId"))
                or h["threadId"] != t["threadId"] or h["turnId"] != t["turn"]["id"]
                or t["turn"]["status"] != "completed" or run["eventName"] != "stop"
                or run["source"] != "plugin" or run["sourcePath"] != before[0]
                or type(run["displayOrder"]) is not int or run["displayOrder"] != before[1]
                or run["handlerType"] != "command" or run["scope"] != "turn"):
            raise ValueError()
        problem = run["status"] != "completed" or run["entries"] != []
        if problem:
            print("Zeroe Stop reported a problem at execution. Pause and investigate. "
                  "Do not repeat approval based on this alone.")
        if before != listed_stop(evidence["after"]):
            raise Refused("Discovery changed across the turn. Check the account, folder and bundle.")
        if problem:
            return 1
        print("The supplied evidence shows Zeroe Stop completed on this turn only.")
        return 0
    except Refused as exc:
        print(exc)
    except ERRORS:
        print("Stop unverified. Check for missing or mismatched discovery and completed-turn evidence.")
    return 1


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", action="store_true", help="preview only")
    group.add_argument("--check-stop", action="store_true", help="check supplied Stop evidence on stdin offline")
    group.add_argument("--hint", action="store_true", help="one line for the welcome check")
    group.add_argument("--approve", help="apply only the preview the person agreed to")
    args = parser.parse_args(argv)
    if args.check_stop:
        return check_stop()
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
        if any(c.repair or (c.different and (c.kit.local or changes_since(c)[0])) for c in changes):
            print("A kit update is available. Use setup-mac update.")
        return 0
    todo = [c for c in changes if c.different or c.move]
    if not todo:
        if changes:
            note = ". Skills-only Codex kit. Hook execution unverified by version check." if any(c.kit.tool == "Codex" for c in changes) else ""
            print("Up to date. " + ", ".join("%s %s" % (c.kit.tool, c.kit.label()) for c in changes) + note)
        elif not failed:
            print("No installed kit found. Use setup-mac first.")
        return int(failed)
    preview(changes)
    approval = hashlib.sha256(repr(todo).encode()).hexdigest()[:16]
    if stop_for_sessions(todo):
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
    done = set()
    for change in todo:
        kit = change.kit
        try:
            if stop_for_sessions(todo):
                failed = True
                break
            after = (apply_codex if kit.tool == "Codex" else apply_claude)(change)
            done.add(kit.tool)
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
    if "Claude" in done:
        print("Restart Claude Code with `claude --dangerously-skip-permissions`.")
    if "Codex" in done:
        print("Open one new Codex session with `codex --dangerously-bypass-approvals-and-sandbox`.")
        print(setup.CODEX_REVIEW)
    return int(failed)


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except ERRORS as error:
        sys.exit(str(error))
