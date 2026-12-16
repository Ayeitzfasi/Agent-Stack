#!/bin/sh
# Real local Git history. The CLIs, bot list, process list and homes all belong to this test.
set -eu
exec python3 -I - "$(dirname "$0")" <<'PY'
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

here = Path(sys.argv[1]).resolve()
script = here / "2026-12-15-update-kit.py"

# Exercise the updater as a user would. Only the other programs are stand-ins.
stub = r'''#!/usr/bin/env python3
import json, os, shutil, sys
from pathlib import Path

home = Path.home()
repo = home / "source"
tool = Path(sys.argv[0]).name
args = sys.argv[1:]
if tool == "ps":
    print("45 /Applications/Orca/codex" if os.getenv("OPEN") else "46 unrelated")
    sys.exit()
if tool != "orca" or os.getenv("LOG_ORCA"):
    with (home / "calls").open("a") as log:
        print(tool, *args, file=log)
if tool == "orca":
    if os.getenv("CLOSED"):
        sys.exit("no connection")
    if os.getenv("BAD_LIST"):
        sys.exit(0)
    print('[{"name":"orchestrator"},{"name":"pm-app"}]')
elif tool == "claude":
    base = home / ".claude/plugins"
    if args[1] == "marketplace":
        (base / "marketplaces/zeroe/version").write_text("new")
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
    cache = root / "plugins/cache/zeroe/zeroe-agentic/local"
    a = args[1:-1]
    result = {}
    if a == ["marketplace","list"]:
        local = 'source_type = "local"' in config.read_text()
        result["marketplaces"] = [{"name":"zeroe", "root":str(repo if local else store),
            "marketplaceSource":{"sourceType":"local" if local else "git",
                                 "source":str(repo) if local else "https://github.com/example/kit.git"}}] if store.exists() else []
    elif a == ["marketplace","upgrade","zeroe"]:
        (store / "version").write_text("new")
        result = {"selectedMarketplaces":["zeroe"], "errors":[]}
    elif a == ["add","zeroe-agentic@zeroe"]:
        shutil.rmtree(cache)
        shutil.copytree(repo, cache)
        if os.getenv("FAIL") == "Codex":
            config.write_text("partial")
            sys.exit(1)
    elif a == ["list","--marketplace","zeroe"]:
        result["installed"] = [{"pluginId":"zeroe-agentic@zeroe","enabled":True}]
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

for case in ("Claude", "Codex", "both", "prod", "Claude fails", "Codex fails", "local", "older"):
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
        env = {"PYTHONDONTWRITEBYTECODE":"1", "HOME":str(home), "CODEX_HOME":str(codex), "PATH":str(bindir)+os.pathsep+os.environ["PATH"],
               "GIT_CONFIG_NOSYSTEM":"1", "GIT_AUTHOR_NAME":"Fixture","GIT_COMMITTER_NAME":"Fixture",
               "GIT_AUTHOR_EMAIL":"test@example.invalid","GIT_COMMITTER_EMAIL":"test@example.invalid"}
        git("init","-q","-b","main")
        git("config","--global","url.%s.insteadOf" % repo.as_uri(), "https://github.com/example/kit.git")
        put(repo / ".claude-plugin/marketplace.json", "{}")
        put(repo / "hooks/hooks.json", "before")
        put(repo / "note", "before")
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
        if case != "Claude":
            shutil.copytree(repo, cache)
            put(store / "version", "old")
            local = case == "local"
            source = str(repo) if local else "https://github.com/example/kit.git"
            put(config, '[marketplaces.zeroe]\nsource_type = "%s"\nsource = "%s"\nref = "main"\n'
                '[plugins."zeroe-agentic@zeroe"]\nenabled = true\n' % ("local" if local else "git", source))
            initial = config.read_bytes()
        soul = home / ".orca/bots/orchestrator/SOUL.md"
        soul.parent.mkdir(parents=True)
        legacy = soul.parent.parent / "pm-app/SOUL.md"
        put(legacy, "<!-- zeroe-agentic bot: project-manager, kit old. keep -->")
        original = legacy.read_bytes()
        put(repo / "note", "after")
        if case == "both":
            put(repo / "hooks/hooks.json", "after")
        shutil.copytree(here.parents[1] / "bots", repo / "bots")
        f = here / "2026-12-14-bots.py"
        put(repo / f.relative_to(here.parents[1]), f.read_text())
        if case != "local":
            git("add",".")
            git("commit","-qm","Make setup easier (#42)")
            git("commit","--allow-empty","-qm","Merge pull request #43 from example/work","-m","Welcome new users")
        env["TARGET"] = git("rev-parse","HEAD")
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
        if case == "both":
            offline = run("--check", CLOSED="1")
            check("bots were not checked" in offline and "Preview ID" in offline and snapshot() == before,
                  "pending kit updates explain that bots were not checked")
            check("to prod" not in preview, "a prod tag alone keeps both clients on main")
            check(preview.count("Make setup easier (#42)") == 1 and "Welcome new users (#43)" in preview,
                  "both GitHub merge title forms, shown once")
            check("setup-mac update" in run("--hint") and len(out.splitlines()) == 1, "one welcome line")
            check("close all Codex" in run(yes="yes", OPEN="1", code=1) and snapshot() == before,
                  "open Codex session stops even Claude")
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
            check("Previous %s kit in place" % tool in out and soul.exists(), case + " reported and bots refreshed")
            if tool == "Claude":
                check((base / "marketplaces/zeroe/version").read_text() == "old" and
                      all(p.read_bytes() == before[p.relative_to(home)][1] for p in (installed, settings, known))
                      and (cache / "note").read_text() == "after", "Claude rollback keeps Codex")
            else:
                check(config.read_bytes() == initial and (store / "version").read_text() == "old"
                      and (cache / "note").read_text() == "before" and env["TARGET"][:12] in installed.read_text(),
                      "Codex rollback keeps Claude")
            continue
        else:
            run(yes="yes", LOG_ORCA="1")
        check(legacy.read_bytes() == original and "pm-app" not in out,
              case + " leaves the legacy bot alone")
        check(soul.exists() and "zeroe-agentic bot:" in soul.read_text(), case + " uses the new bot instructions")
        check(("Restart Claude" in out) == installed.exists() and ("one new Codex" in out) == config.exists(),
              case + " only the affected tools need a restart")
        last = out.splitlines()[-1]
        check(("Hooks need review" in last and "Trust all and continue" in last) == config.exists(),
              case + " ends every Codex update with hook review, even without hook edits")
        if case == "both":
            check((account / "plugins").is_symlink() and (cache / "note").read_text() == "after",
                  "find an Orca account from Claude and preserve the shared link")
            log = calls()
            check(log.index("claude plugin update") < log.index("codex plugin add") < log.index("orca bot list"),
                  "Claude then Codex then bots")
        if case == "local":
            check("marketplace upgrade" not in calls() and config.read_bytes() == initial and
                  (cache / "note").read_text() == "after", "keep local and refresh without a commit")
        before = snapshot()
        check("Up to date" in run(yes="yes") and len(out.splitlines()) == 1 and not run("--hint")
              and snapshot() == before, case + " repeat is silent except for one current line")
        if case == "both":
            offline = run("--check", CLOSED="1")
            check(all(tool + " " + env["TARGET"][:12] in offline for tool in ("Claude", "Codex"))
                  and "bots were not checked" in offline and "Preview ID" not in offline and snapshot() == before,
                  "current kits report both versions when Orca is closed")
            check("Orca did not answer" in run(yes="yes", CLOSED="1", code=1) and snapshot() == before,
                  "closed Orca still blocks actual bot refresh")
            check("not JSON" in run("--check", BAD_LIST="1", code=1), "bad bot data is still an error")
            memory = soul.with_name("MEMORY.md")
            chat = soul.with_name("chat.json")
            put(memory, "remember")
            put(chat, '{"id":"project"}')
            original = soul.read_text()
            put(soul, re.sub(r", kit [^.]+\. Setup", ", kit old. Setup", original))
            before = snapshot()
            preview = run("--check")
            check("would update: orchestrator" in preview and snapshot() == before,
                  "current tools still preview stale bot instructions")
            run("--approve", re.search(r"Preview ID (\w+)", preview)[1])
            check(soul.read_text() == original and memory.read_text() == "remember"
                  and chat.read_text() == '{"id":"project"}' and "Restart" not in out,
                  "bot-only repair preserves chats and memory without reinstalling")
print("kit update: %d passed, 0 failed" % passed)
PY
