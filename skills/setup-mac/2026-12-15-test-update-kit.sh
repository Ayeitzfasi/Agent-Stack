#!/bin/sh
# Real local Git history. The CLIs, process list and homes all belong to this test.
set -eu
exec python3 -I - "$(dirname "$0")" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import sys
import tempfile
from unittest.mock import patch

here = Path(sys.argv[1]).resolve()
fixture_path = str(here / "2026-12-17-package-fixture.py")
fixture = runpy.run_path(fixture_path)
script = here / "2026-12-15-update-kit.py"

# Exercise the updater as a user would. Only the other programs are stand-ins.
stub = r'''#!/usr/bin/env python3
import json, os, runpy, shutil, sys
from pathlib import Path

home = Path.home()
repo = home / "source"
tool = Path(sys.argv[0]).name
args = sys.argv[1:]
if tool == "ps":
    print(os.getenv("OPEN", "unrelated"))
    sys.exit()
with (home / "calls").open("a") as log:
    print(tool, *args, file=log)
root = Path(os.environ.get("CODEX_HOME", home / ".codex"))
cache = root / "plugins/cache/zeroe/zeroe-agentic/local"
fault = os.getenv("FAULT")
if tool == "orca":
    sys.exit("unexpected Orca call")
elif tool == "claude":
    base = Path(os.environ["CLAUDE_CONFIG_DIR"]) / "plugins"
    if args[1] == "marketplace":
        (base / "marketplaces/zeroe/version").write_text("new")
        if fault == "marketplace link":
            (base / "marketplaces/zeroe/redirect").symlink_to(repo)
        if fault == "profile redirect":
            base.unlink()
            base.symlink_to(home / "other")
    else:
        target = os.environ["TARGET"]
        path = base / "cache/zeroe/zeroe-agentic" / target[:12]
        shutil.copytree(repo, path, dirs_exist_ok=True)
        (base / "installed_plugins.json").write_text(json.dumps({"plugins":{"zeroe-agentic@zeroe":[{
            "version":target[:12], "installPath":str(path)}]}}))
        if os.getenv("FAIL") == "Claude":
            sys.exit(1)
elif args == ["app-server"]:
    for line in sys.stdin:
        request = json.loads(line)
        if request.get("method") in ("hooks/list", "skills/list"):
            after = (home / "added").exists()
            key = request["method"].split("/")[0]
            host = dict(source="user", eventName="stop", enabled=True, command="true")
            hooks = [host, dict(host, source="plugin", pluginId="other@elsewhere")]
            if after and fault == "other":
                hooks[1]["enabled"] = False
            if after and fault == "zeroe" or (cache.exists() and not (cache / ".codex-plugin").exists()):
                hooks.append(dict(host, source="plugin", pluginId="zeroe-agentic@zeroe"))
            skills = [dict(pluginId="zeroe-agentic@zeroe", name="zeroe-agentic:"+p.parent.name,
                           path=str(p), enabled=True) for p in (cache / "skills").glob("*/SKILL.md")]
            if after and skills:
                if fault == "disabled":
                    skills[0]["enabled"] = False
                if fault == "missing":
                    skills.pop()
                if fault == "duplicate":
                    skills.append(skills[0])
                if fault == "path":
                    skills[0]["path"] = str(repo / "note")
            row = dict(cwd=request["params"]["cwds"][0], hooks=hooks, skills=skills, errors=[], warnings=[])
            if after and fault in ("errors", "warnings"):
                row[fault] = ["private warning"]
            print(json.dumps(dict(id=request["id"],result=dict(data=[row]))), flush=True)
        if request.get("method") == "config/value/write":
            config = Path(os.environ["CODEX_HOME"]) / "config.toml"
            assert request["params"] == {"keyPath":"marketplaces.zeroe.ref","value":"prod","mergeStrategy":"replace"}
            config.write_text(config.read_text().replace('ref = "main"', 'ref = "prod"'))
            print(json.dumps({"id":request["id"],"result":{"status":"ok"}}), flush=True)
        if request.get("method") == "config/read":
            print(json.dumps({"id":request["id"],"result":{"config":{"project_doc_fallback_filenames":["CLAUDE.md"]}}}), flush=True)
else:
    root = Path(os.environ["CODEX_HOME"])
    config = root / "config.toml"
    store = root / ".tmp/marketplaces/zeroe"
    local = 'source_type = "local"' in config.read_text()
    a = args[1:-1]
    result = {}
    if a == ["marketplace","list"]:
        result["marketplaces"] = [{"name":"zeroe", "root":str(repo if local else store),
            "marketplaceSource":{"sourceType":"local" if local else "git",
                                 "source":str(repo) if local else "https://github.com/example/kit.git"}}] if store.exists() else []
    elif a == ["marketplace","upgrade","zeroe"]:
        shutil.rmtree(store)
        shutil.copytree(repo, store)
        ref = "prod" if 'ref = "prod"' in config.read_text() else "main"
        runpy.run_path(os.environ["FIXTURE"])["receipt"](
            store, "https://github.com/example/kit.git", os.environ["TARGET"],
            "bad" if fault == "catalog receipt" else ref)
        result = {"selectedMarketplaces":["zeroe"], "errors":[]}
    elif a == ["add","zeroe-agentic@zeroe"]:
        assert not cache.parent.exists()
        shutil.copytree(repo if local else store, cache)
        if fault == "cache receipt":
            (cache / ".codex-marketplace-install.json").write_text("{}")
        (home / "added").touch()
        if fault == "residue":
            (cache.parent / "stale").mkdir()
        if fault == "manifest":
            (cache / ".codex-plugin/plugin.json").write_text("{}")
        if fault == "hook":
            (cache / "hooks/hooks.json").write_text("{}")
        if fault == "content":
            (cache / "note").write_text("unexpected")
        if fault == "source":
            config.write_text(config.read_text().replace("example/kit", "example/other"))
        if os.getenv("FAIL") == "Codex":
            config.write_text("partial")
            sys.exit(1)
    elif a == ["list","--marketplace","zeroe"]:
        result["installed"] = [dict(pluginId="zeroe-agentic@zeroe", enabled=fault!="plugin",
            installed=True, version="local", source=dict(source="local",path=str(repo if local else store)),
            marketplaceSource=dict(sourceType="local" if local else "git",
                                   source=str(repo) if local else "https://github.com/example/kit.git"))]
    else:
        sys.exit(2)
    print(json.dumps(result))
'''

passed = 0
def check(ok, name):
    global passed
    if not ok:
        raise AssertionError(name + "\n" + out)
    passed += 1
    print("OK", name)

def put(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value)

def git(*args):
    return subprocess.check_output(["git", *args], cwd=repo, env=env, text=True).strip()

def run(*opts, yes="", code=0, **extra):
    global out
    result = subprocess.run([sys.executable, "-I", str(script), *opts], env=dict(env, **extra),
                            cwd=home, text=True, input=yes, capture_output=True, timeout=40)
    out = result.stdout + result.stderr
    assert result.returncode == code, out
    return out

def snapshot():
    return {p.relative_to(home): (p.stat().st_mtime_ns, p.read_bytes())
            for p in home.rglob("*") if p.is_file() and not p.is_symlink()}

def calls():
    return (home / "calls").read_text() if (home / "calls").exists() else ""

def fixture_bundle(root):
    # Codex 0.178.0 plugin_fingerprint.rs for our ordinary files and directories only.
    h = hashlib.sha256(b"codex-plugin-bundle-v1")
    def visit(path):
        if path.name in ("__pycache__", ".venv") or path.name.endswith((".pyc", ".egg-info")):
            return
        name = os.fsencode(path.relative_to(root)) if path != root else b""
        h.update(len(name).to_bytes(8, "little") + name)
        if path.is_dir():
            h.update(b"directory")
            for child in sorted(path.iterdir()):
                visit(child)
        else:
            data = path.read_bytes()
            h.update(b"file" + len(data).to_bytes(8, "little") + data)
    visit(root)
    return "sha256:" + h.hexdigest()

def receipt_checks():
    record = cache / ".codex-marketplace-install.json"
    valid = record.read_bytes()
    fields = json.loads(valid)
    check(valid == (store / record.name).read_bytes() and fields["revision"] == env["TARGET"]
          and (cache / "note").read_text() == "after", "upgrade copies the activated Git receipt and new files")

    def repair(reason):
        before = snapshot()
        check("Repair" in run("--check") and snapshot() == before, "read-only repair for " + reason)

    for key, value in (("source_type", "local"), ("source", "https://github.com/example/other.git"),
                       ("ref_name", "prod"), ("revision", old), ("revision", env["TARGET"][:12]),
                       ("sparse_paths", ["skills"]), ("sparse_paths", None), ("unknown", 1)):
        record.write_text(json.dumps(dict(fields, **{key:value})))
        repair("wrong " + key)
    for reason, bad in (("truncated JSON", b"{"), ("array", b"[]"), ("missing fields", b"{}"),
                        ("invalid UTF-8", b"\xff"), ("duplicate field", b'{"revision":"bad",' + valid[1:]),
                        ("oversized receipt", b" " * 4096 + valid)):
        record.write_bytes(bad)
        repair(reason)
    record.write_bytes(valid)
    record.chmod(0o755)
    repair("executable receipt")
    record.chmod(0o644)
    record.unlink()
    check("Up to date" in run("--check"), "ordinary Git without a receipt")
    saved = home / "record"
    saved.write_bytes(valid)
    record.symlink_to(saved)
    repair("symlink receipt")
    record.unlink()
    os.link(saved, record)
    repair("hard-linked receipt")
    record.unlink()
    os.mkfifo(record)
    check("Repair" in run("--check"), "receipt FIFO refused without reading")
    record.unlink()
    record.mkdir()
    repair("receipt directory")
    record.rmdir()
    record.write_bytes(valid)
    for extra in (cache / "extra", cache / "skills" / record.name):
        extra.write_bytes(valid)
        repair("unexpected " + extra.parent.name + " file")
        extra.unlink()
    (cache / "note").chmod(0o644)
    repair("changed tracked executable mode")
    (cache / "note").chmod(0o755)
    # The checkout may contain a reserved tracked path overwritten by a valid-looking receipt.
    tracked = home / "tracked"
    shutil.copytree(cache, tracked)
    git("-C", str(tracked), "add", record.name)
    git("-C", str(tracked), "commit", "-qm", "Track receipt")
    head = git("-C", str(tracked), "rev-parse", "HEAD")
    fixture["receipt"](tracked, source, head)
    setup = runpy.run_path(str(here / "2026-12-13-setup-mac.py"))
    try:
        with patch.dict(os.environ, env, clear=True):
            trusted = setup["codex_git_source"](config, ("example/kit", "main"))
            setup["codex_package"](tracked, git_source=trusted)
    except setup["Refused"] as error:
        check("Unexpected Codex Git marketplace receipt" in str(error), "tracked receipt never bypasses Git")
    else:
        raise AssertionError("tracked receipt was ignored")
    config.write_text(initial.decode().replace('ref = "main"', 'ref = "main"\nsparse_paths = ["skills"]'))
    repair("sparse configuration")
    config.write_bytes(initial)
    (store / record.name).unlink()
    before = snapshot()
    check("Up to date" in run("--check") and not run("--hint") and snapshot() == before,
          "same revision with a receipt only in the cache is current and read-only")
    (store / record.name).write_bytes(valid)

def stop_checks():
    path = str(cache / "hooks/hooks.json")
    approved = fixture_bundle(cache)
    def listing(bundle):
        hooks = [dict(pluginId="zeroe-agentic@zeroe", source="plugin", sourcePath=path,
                      eventName=event, displayOrder=i, enabled=True, handlerType="command",
                      trustStatus="trusted", currentHash="sha256:" + str(i)*64 + "/" + bundle)
                 for i, event in enumerate(("sessionStart", "sessionStart", "sessionEnd", "stop"))]
        return dict(cwd=str(home), hooks=hooks, errors=[], warnings=[])
    result = dict(eventName="stop", source="plugin", sourcePath=path, handlerType="command",
                  displayOrder=3, scope="turn", status="completed", entries=[])
    evidence = dict(before=listing(approved), after=listing(approved),
                    hook=dict(method="hook/completed", params=dict(threadId="private-thread",
                              turnId="private-turn", run=result)),
                    turn=dict(method="turn/completed", params=dict(threadId="private-thread",
                              turn=dict(id="private-turn", status="completed"))))
    def expect(data, label, message="unverified", code=1):
        before = snapshot()
        run("--check-stop", yes=data if isinstance(data, str) else json.dumps(data), code=code)
        check(message in out and "private" not in out and str(home) not in out and approved not in out
              and snapshot() == before, "offline, redacted and read-only: " + label)
    expect(evidence, "matching turn", "completed on this turn only", 0)
    expect({"before": evidence["before"]}, "discovery alone")
    expect("private malformed", "invalid JSON")
    expect(" " * 65537, "over limit")
    for key, val in (("sourcePath", "/private/other/hooks/hooks.json"), ("eventName", "sessionStart"),
                     ("displayOrder", 4)):
        with patch.dict(result, {key:val}):
            expect(evidence, "wrong " + key)
    for field in ("threadId", "turnId"):
        with patch.dict(evidence["hook"]["params"], {field:"another"}):
            expect(evidence, "different " + field)
    with patch.dict(evidence["turn"]["params"]["turn"], status="interrupted"):
        expect(evidence, "interrupted turn")
    with patch.dict(evidence["after"], cwd="/private/another"):
        expect(evidence, "different folder", "Discovery changed")
    with patch.dict(evidence["after"], errors=[{"message":"private error"}]):
        expect(evidence, "listing error")
    with patch.dict(result, status="failed", entries=[dict(kind="error",
                    text="private plugin contents changed; hook approval required")]):
        expect(evidence, "trusted listing but rejected Stop", "problem at execution")
    stop = evidence["before"]["hooks"][-1]
    for status in ("untrusted", "modified"):
        with patch.dict(stop, trustStatus=status):
            expect(evidence, status, "approval gap")
    with patch.dict(stop, enabled=False):
        expect(evidence, "disabled hook")
    with patch.dict(stop, currentHash=""):
        expect(evidence, "missing hash")
    with patch.dict(evidence["before"], hooks=[stop] * 4):
        expect(evidence, "duplicate Stop")
    assert fixture_bundle(cache) == approved
    put(cache / "__pycache__/fixture.pyc", "ignored")
    check(fixture_bundle(cache) == approved, "bytecode excluded")
    for file in (".git/FETCH_HEAD", ".DS_Store", "note"):
        put(cache / file, "private change")
        current = fixture_bundle(cache)
        before = snapshot()
        status = run("--check")
        check(current != approved and ("Repair" in status if file == "note" else
              "Up to date" in status and "unverified" in status)
              and snapshot() == before,
              file + " can change the bundle at the same HEAD")
        with patch.dict(evidence, after=listing(current)):
            expect(evidence, "changed " + file, "Discovery changed")
        approved = current

def profile_checks():
    profile = home / "Orca profile"
    profile.mkdir()
    link = profile / "plugins"
    link.symlink_to(base)
    record = json.loads(installed.read_text())
    entry = record["plugins"]["zeroe-agentic@zeroe"][0]
    def record_path(path):
        entry["installPath"] = str(path)
        installed.write_text(json.dumps(record))
    recorded = link / root.relative_to(base)
    record_path(recorded)
    if case == "main home":
        return
    env["CLAUDE_CONFIG_DIR"] = str(profile)
    if case == "profile with main path":
        record_path(root)
        return

    def refused(label):
        before = snapshot()
        run(yes="yes", code=1)
        check("link" in out and not calls() and snapshot() == before, label)

    other = home / "other"
    shutil.copytree(base, other)
    link.unlink()
    link.symlink_to(other)
    refused("refuse a profile linked to an unrelated copy")
    hop = home / "hop"
    hop.symlink_to(base)
    link.unlink()
    link.symlink_to(hop)
    refused("refuse a chain of links to the shared folder")
    link.unlink()
    base.rename(home / "moved")
    base.symlink_to(home / "moved")
    link.symlink_to(base)
    refused("refuse a linked main plugins folder")
    base.unlink()
    (home / "moved").rename(base)
    for folder in (root, base / "marketplaces/zeroe"):
        nested = folder / "nested"
        nested.symlink_to(other)
        refused("refuse a link under " + folder.parent.name)
        nested.unlink()
    alias = home / "alias"
    alias.symlink_to(root.parent)
    record_path(alias / root.name)
    run(yes="yes", code=1)
    check("Unexpected Claude kit folder" in out and not calls(), "refuse a cache alias in installPath")
    record_path(root)
    run(yes="yes", code=1, FAULT="profile redirect")
    check("link" in out and link.resolve() == other and "claude plugin update" not in calls()
          and (base / "marketplaces/zeroe/version").read_text() == "old"
          and not (other / root.relative_to(base).parent / env["TARGET"][:12]).exists(),
          "stop before the next command when the profile link changes and restore the real store")
    link.unlink()
    link.symlink_to(base)
    run(yes="yes", code=1, FAULT="marketplace link")
    check("Previous Claude kit in place" in out and "claude plugin marketplace update" in calls()
          and "claude plugin update" not in calls() and (base / "marketplaces/zeroe/version").read_text() == "old"
          and not (base / "marketplaces/zeroe/redirect").is_symlink(),
          "roll back a marketplace link before updating the plugin")
    before = snapshot()
    run(yes="yes", FAIL="Claude", code=1)
    check("claude plugin update" in calls() and "Previous Claude kit in place" in out and link.is_symlink()
          and not (root.parent / env["TARGET"][:12]).exists()
          and all(p.read_bytes() == before[p.relative_to(home)][1]
                  for p in (installed, known, root / "note", base / "marketplaces/zeroe/version")),
          "restore shared Claude files after a failed profile update")
    record_path(recorded)

shared_cases = ("profile", "main home", "profile with main path")
for case in ("Claude", *shared_cases, "Codex", "both", "prod", "Claude fails", "Codex fails", "local", "older"):
    with tempfile.TemporaryDirectory(prefix="kit update ") as folder:
        home = Path(folder).resolve()
        bindir = home / "bin"
        bindir.mkdir()
        for tool in ["claude","codex","ps","orca"]:
            put(bindir / tool, stub)
            (bindir / tool).chmod(0o755)
        repo = home / "source"
        repo.mkdir()
        codex = home / ".codex"
        env = {"FIXTURE":fixture_path, "PYTHONDONTWRITEBYTECODE":"1", "HOME":str(home), "CODEX_HOME":str(codex), "PATH":str(bindir)+os.pathsep+os.environ["PATH"],
               "GIT_CONFIG_NOSYSTEM":"1", "GIT_AUTHOR_NAME":"Fixture","GIT_COMMITTER_NAME":"Fixture",
               "GIT_AUTHOR_EMAIL":"test@example.invalid","GIT_COMMITTER_EMAIL":"test@example.invalid"}
        git("init","-q","-b","main")
        git("config","--global","url.%s.insteadOf" % repo.as_uri(), "https://github.com/example/kit.git")
        put(repo / ".claude-plugin/marketplace.json", "{}")
        put(repo / "hooks/hooks.json", "before")
        put(repo / "note", "before")
        if case == "Codex":
            fixture["populate"](repo)  # A healthy skills-only kit, one release behind.
            (repo / "note").chmod(0o755)
        git("add",".")
        git("commit","-qm","Initial")
        old = git("rev-parse","HEAD")
        base = home / ".claude/plugins"
        installed = base / "installed_plugins.json"
        known = base / "known_marketplaces.json"
        settings = home / ".claude/settings.json"
        if case not in ("Codex", "local"):
            root = base / "cache/zeroe/zeroe-agentic" / old[:12]
            shutil.copytree(repo, root)
            src = {"zeroe":{"source":{"source":"github","repo":"example/kit","ref":"main"}}}
            put(known, json.dumps(src))
            put(settings, json.dumps({"extraKnownMarketplaces":src, "keep":1}))
            put(installed, json.dumps({"plugins":{"zeroe-agentic@zeroe":[{"version":old[:12]}]}}))
            put(base / "marketplaces/zeroe/version", "old")
        config = codex / "config.toml"
        store = codex / ".tmp/marketplaces/zeroe"
        cache = codex / "plugins/cache/zeroe/zeroe-agentic/local"
        if case not in ("Claude", *shared_cases):
            shutil.copytree(repo, cache)
            put(store / "version", "old")
            local = case == "local"
            source = str(repo) if local else "https://github.com/example/kit.git"
            put(config, '[marketplaces.zeroe]\nsource_type = "%s"\nsource = "%s"\nref = "main"\n'
                '[plugins."zeroe-agentic@zeroe"]\nenabled = true\n' % ("local" if local else "git", source))
            initial = config.read_bytes()
            if case == "Codex":
                fixture["receipt"](cache, source, old)
        soul = home / ".orca/bots/orchestrator/SOUL.md"
        for name in ("orchestrator", "knowledge", "pm-app", "custom"):
            folder = soul.parent.parent / name
            put(folder / "SOUL.md", "Owner edit\n<!-- zeroe-agentic bot: %s, kit old. keep -->\n" % name)
            put(folder / "MEMORY.md", "private notes")
            put(folder / "chat.json", '{"id":"home"}')
        put(home / ".zeroe-agentic/profile.json", '{"trustedBots":["custom"]}')
        put(home / ".zeroe-agentic/coordinator/existing/state.json", '{"run_id":"existing"}')
        put(repo / "note", "after")
        fixture["populate"](repo)
        # Even a target containing an older shared installer must not be invoked.
        put(repo / "skills/setup-mac/2026-12-14-bots.py",
            "from pathlib import Path\n(Path.home() / 'bot-install').touch()")
        if case != "local":
            git("add",".")
            git("commit","-qm","Make setup easier (#42)")
            git("commit","--allow-empty","-qm","Merge pull request #43 from example/work","-m","Welcome new users")
        env["TARGET"] = git("rev-parse","HEAD")
        if case in shared_cases:
            profile_checks()
        if case in ("both", "prod"):
            git("tag", "prod", old)
        if case in ("prod", "Claude fails", "Codex fails"):
            git("branch","prod")
        if case == "older":
            git("branch","prod",old)
            cache.rename(home / "previous")
            for root in (cache, base / "cache/zeroe/zeroe-agentic" / env["TARGET"][:12]):
                shutil.copytree(repo, root)
            put(installed, json.dumps({"plugins":{"zeroe-agentic@zeroe":[{"version":env["TARGET"][:12]}]}}))
            check(not run("--hint"), "an older prod is not advertised as newer")
            check("older than" in run("--check"), "an older prod is explained")
            continue
        if case == "both":
            # From Claude or Terminal with no inherited Orca account. The plugin files are shared.
            account = home / "Library/Application Support/orca/codex-accounts/default/home"
            account.mkdir(parents=True)
            (account / "plugins").symlink_to(codex / "plugins")
            config.rename(account / "config.toml")
            config = account / "config.toml"
            (codex / ".tmp").rename(account / ".tmp")
            env.pop("CODEX_HOME")
        before = snapshot()
        preview = run("--check")
        after = snapshot()
        changed = [str(p) for p in before.keys() | after.keys() if before.get(p) != after.get(p)]
        check("Preview ID" in preview and not changed, case + " preview leaves the home untouched" + (str(changed) if changed else ""))
        if case == "Codex":
            check(old[:12] in preview and env["TARGET"][:12] in preview and "Repair" not in preview,
                  "old Git receipt needs an update, not repair")
            run(yes="yes", code=1, FAULT="cache receipt")
            check("Previous Codex kit in place" in out and config.read_bytes() == initial
                  and (store / "version").read_text() == "old" and (cache / "note").read_text() == "before"
                  and json.loads((cache / ".codex-marketplace-install.json").read_text())["revision"] == old,
                  "bad new receipt rolls back the Git upgrade")
        if case == "both":
            check("Bots and trust stay unchanged" in preview, "preview excludes bot edits")
            check("to prod" not in preview, "a prod tag alone keeps both clients on main")
            check(preview.count("Make setup easier (#42)") == 1 and "Welcome new users (#43)" in preview,
                  "both GitHub merge title forms, shown once")
            check("setup-mac update" in run("--hint") and len(out.splitlines()) == 1, "one welcome line")
            check("close all Codex" in run(yes="yes", OPEN="/private folder/codex", code=1) and snapshot() == before,
                  "open Codex session stops even Claude")
            check("close all Codex" in run(yes="yes", OPEN="codex", code=1) and snapshot() == before,
                  "a bare process name also stops the update")
            check("python3 -I" in run("--check", CODEX_THREAD_ID="inside", CODEX_HOME=str(account)) and "CODEX_HOME=" in out
                  and "Preview ID" not in out and snapshot() == before, "one terminal command from Codex")
            check("preview changed" in run("--approve", "stale", code=1) and snapshot() == before,
                  "stale approval rejected")
        if case == "prod":
            check("uses main" in preview and "to prod" in preview, "prod move explained")
            check("Nothing changed" in run(yes="no") and snapshot() == before, "decline preserves both tools")
            run("--approve", re.search(r"Preview ID (\w+)",preview)[1])
            check('ref = "prod"' in config.read_text() and json.loads(known.read_text())["zeroe"]["source"]["ref"] == "prod"
                  and json.loads(settings.read_text())["keep"] == 1, "both move after approval, settings kept")
        elif case.endswith("fails"):
            tool = case.split()[0]
            run(yes="yes", FAIL=tool, code=1)
            check("Previous %s kit in place" % tool in out, case + " reported")
            if tool == "Claude":
                check((base / "marketplaces/zeroe/version").read_text() == "old" and
                      all(p.read_bytes() == before[p.relative_to(home)][1] for p in (installed, settings, known))
                      and (cache / "note").read_text() == "after", "Claude rollback keeps Codex")
            else:
                check(config.read_bytes() == initial and (store / "version").read_text() == "old"
                      and (cache / "note").read_text() == "before" and env["TARGET"][:12] in installed.read_text(),
                      "Codex rollback keeps Claude")
        else:
            run(yes="yes")
        if case in shared_cases:
            check("Claude updated" in out and (home / "Orca profile/plugins").is_symlink()
                  and (root.parent / env["TARGET"][:12] / "note").read_text() == "after",
                  case + " updates the shared cache and preserves the profile link")
        private = lambda files: {p:v for p,v in files.items() if p.parts[0] in (".orca", ".zeroe-agentic")}
        check(private(snapshot()) == private(before) and not (home / "bot-install").exists()
              and "orca " not in calls(), case + " never calls a bot installer or touches bots, trust or runs")
        if case.endswith("fails"):
            continue
        check(("Restart Claude" in out) == installed.exists() and ("one new Codex" in out) == config.exists(),
              case + " only the affected tools need a restart")
        last = out.splitlines()[-1]
        check(("Hooks need review" in last and "fresh Orca Codex terminal" in last and\
               "Only the owner decides" in last and "Existing chats" in last) == config.exists(),
              case + " ends every Codex update with hook review, even without hook edits")
        if case == "both":
            check((account / "plugins").is_symlink() and (cache / "note").read_text() == "after",
                  "find an Orca account from Claude and preserve the shared link")
            log = calls()
            check(log.index("claude plugin update") < log.index("codex plugin add"),
                  "Claude then Codex")
        if case == "local":
            same_name = fixture["receipt"](cache, "https://github.com/example/kit.git", old)
            check("Preview ID" in run("--check"), "local comparison counts even a receipt-shaped file")
            same_name.unlink()
            check("marketplace upgrade" not in calls() and config.read_bytes() == initial and
                  (cache / "note").read_text() == "after", "keep local and refresh without a commit")
        before = snapshot()
        check("Up to date" in run(yes="yes") and len(out.splitlines()) == 1 and not run("--hint")
              and snapshot() == before, case + " repeat is silent except for one current line")
        check("Up to date" in run("--check") and "Preview ID" not in out and snapshot() == before,
              case + " no bot-only repair or install on repeat")
        if case == "Codex":
            receipt_checks()
            stop_checks()
            check("Repair" in run("--check"), "same revision Git content drift requires repair")
            (cache / "note").write_text("after")
            (cache / ".codex-plugin/plugin.json").unlink()
            check("Repair" in run("--check"), "missing manifest alone requires repair")
            (cache.parent / "old").mkdir()
            preview = run("--check")
            check("Repair" in preview and "same revision" in preview, "same SHA legacy and stale cache preview")
            def protected():
                return {p.relative_to(codex):p.read_bytes() for p in codex.rglob("*") if p.is_file()}
            original = protected()
            for fault in ("catalog receipt", "cache receipt", "manifest", "hook", "content", "source", "residue", "plugin", "other",
                          "zeroe", "missing", "duplicate", "disabled", "path", "errors", "warnings"):
                (home / "added").unlink(missing_ok=True)
                run(yes="yes", code=1, FAULT=fault)
                check("Previous Codex kit in place" in out and "private warning" not in out
                      and protected() == original and (cache.parent / "old").is_dir(),
                      "same revision rollback on " + fault)
            run("--approve", re.search(r"Preview ID (\w+)", preview)[1])
            check("Codex updated" in out and not (cache.parent / "old").exists()
                  and "Up to date" in run("--check"), "same revision clean repair and repeat")
            cache.rename(cache.parent / "stale")
            check("Repair" in run("--check") and "Codex updated" in run(yes="yes")
                  and cache.is_dir(), "enabled account recovers missing local tree")

print("kit update: %d passed, 0 failed" % passed)
PY
