#!/bin/sh
# Legacy entry points must be inert, even for a stale updater and edited kit files.
HERE=$(cd "$(dirname "$0")" && pwd -P)
SCRIPT="$HERE/2026-12-14-bots.py"
PY=$(command -v python3) || exit 1
T=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-bots-test.XXXXXX") || exit 1
T=$(cd "$T" && pwd -P)
trap 'rm -rf "$T"' EXIT
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
export HOME="$T/home"
export ORCA_BOTS_DIR="$HOME/bots" ZEROE_AGENTIC_DIR="$HOME/za"
mkdir -p "$T/bin" "$ZEROE_AGENTIC_DIR"
printf '%s\n' '#!/bin/sh' 'echo "$*" >> "$HOME/calls"' 'exit 1' > "$T/bin/orca"
chmod +x "$T/bin/orca"
export PATH="$T/bin:$PATH"
snapshot() { find "$HOME" -type f -exec cksum {} + | sort; }
for kind in empty customised; do
  if [ "$kind" = customised ]; then
    printf '%s\n' '{"trustedBots":["custom"]}' > "$ZEROE_AGENTIC_DIR/profile.json"
    for name in orchestrator knowledge pm-app custom; do
      mkdir -p "$ORCA_BOTS_DIR/$name"
      printf 'Owner edit\n<!-- zeroe-agentic bot: %s, kit old. keep -->\n' "$name" > "$ORCA_BOTS_DIR/$name/SOUL.md"
      echo notes > "$ORCA_BOTS_DIR/$name/MEMORY.md"
    done
  fi
  snapshot > "$T/before"
  for args in 'plan' 'plan --agent codex' 'install' 'install --shared --dry-run' 'install --shared' \
              'trust --dry-run' 'trust' 'plan --project example/app' 'install --project example/app' \
              'trust --project example/app' 'install --definitions missing'; do
    if "$PY" -I "$SCRIPT" $args > "$T/out" && grep -q '/project-bot' "$T/out" &&
        ! grep -q 'orca bot create' "$T/out" && snapshot | cmp -s "$T/before" -; then ok
    else bad "$kind: $args"; fi
  done
done
for args in '' 'plan --project bad' 'install --shared --project example/app'; do
  "$PY" -I "$SCRIPT" $args > "$T/out" 2>&1
  if [ "$?" = 2 ] && snapshot | cmp -s "$T/before" -; then ok; else bad "invalid: $args"; fi
done

# Three new users. Install metadata, sign-ins and Mac probes are fixtures.
# The kit helpers, template copy, local Git branch, Ledger reservation and run state are real.
"$PY" -I -B - "$HERE" "$T" <<'PY'
import json, os, shlex, shutil, subprocess, sys
from pathlib import Path

kit = Path(sys.argv[1]).parents[1]
cards = json.loads((kit / "bots/2026-12-14-bots.json").read_text())["bots"]
assert {card["name"] for card in cards} == {"orchestrator", "knowledge"}
for card in cards:
    text = (kit / card["soul"]).read_text()
    assert len(text.splitlines()) < 50
    if card["name"] == "knowledge":
        assert text.splitlines()[0] == card["purpose"]
        assert "orca bot connectors --json" in text and "supplied material" in text
    if card["name"] == "orchestrator":
        assert "--expected-version <v> --status needs-you" in text and "--ask" in text and "--option" in text
        assert "Never repeat" in text and "in-progress" in text
        assert "client files, client facts or client logins" in text and "connected tools" in text
    if card["name"] != "orchestrator":
        assert 'orca orchestration reply --id "$MSG" --body-file "$FILE"' in text
for role in ("security", "qa", "project-manager"):
    note = "bots/" + role + "/SOUL.md"
    assert (kit / note).is_file() and note in (kit / "skills/coordinate/SKILL.md").read_text()
print("OK    | card roles, connector fallback, reply routes and requested role notes")
setup_text = (kit / "skills/setup-mac/SKILL.md").read_text()
def section(heading):
    return setup_text.split(heading + "\n", 1)[1].split("\n##", 1)[0]

start = section("## Start from a download or resume")
assert "before the plugin exists" in start and "Creation alone starts no install" in start
assert "From a shell never offer a card" in start
assert start.index("intended account") < start.index("Skip an enabled kit") < start.index("Install each missing kit")
assert "same bot’s Home" in start and "available skills" in start and "Never repeat a completed installation" in start
install = section("## Install or update the kit for Orca Codex")
assert install.index("selected account") < install.index("resume message") < install.index("bot’s own Codex session") < install.index("--codex-kit")
assert "Never run it inside the bot" in install
home_step = section("### Project bot Home")
assert "no owner request" in home_step and "competing evidence" in home_step
assert home_step.index("Reuse") < home_step.index("/project-bot create") < home_step.index("owner to click")
assert home_step.index("direct owner learning request") < home_step.index("/project-bot learn")
assert home_step.index("sourced summary") < home_step.index("explicit approval") < home_step.index("authorised loop work")
assert "draft only" in home_step and "management pending" in home_step and "only if installed and requested" in home_step
assert "Never adopt it as the project" in setup_text and "pending offer" in home_step
assert not any(command in setup_text for command in ("--register", "run-create", "install --shared", "orca bot create"))
review = section("### Codex hook review")
for gate in ("fresh Orca Codex terminal", "Never repeat approval", "permission is absent",
             "If busy", "active workers", "pending decisions", "merges and schedules",
             "saved private handoff", "supported handover", "Without one, stop"):
    assert review.index(gate) < review.index("orca bot new-chat --json"), gate
assert "installed `/coordinate` Home procedure" in review and "keep the old session" in review
assert "keeps history, SOUL and MEMORY" in review
assert setup_text.count("orca bot new-chat --json") == 1
assert "Never reset during setup or update" in review
assert "In the new Home recheck" in review and "On mismatch stop" in review
for role in ("orchestrator", "knowledge", "project-manager"):
    assert "#codex-hook-review" in (kit / "bots" / role / "SOUL.md").read_text()
for path in ("CLAUDE.md", "templates/project/CLAUDE.md"):
    rules = (kit / path).read_text()
    assert "decision 121" in rules and "incumbent" in rules and "verified" in rules
for switch in ("Agent task complete** off", "Terminal bell** off", "Agent needs input** on"):
    assert switch in setup_text
assert "item list --here --all" in setup_text and "--option 'None'" in setup_text
for skill in ("new-project", "adopt-repo"):
    instructions = (kit / "skills" / skill / "SKILL.md").read_text()
    assert "setup-mac/SKILL.md#project-bot-home" in instructions and "Never start a second manager" in instructions
    assert "orchestrator" not in instructions and "--register" not in instructions
    assert "No, exit" in instructions and "Yes, I trust this folder" in instructions
    assert instructions.index("read-screen") < instructions.index("start-terminal --agent claude --account")
    assert "#claude-worker-account-setup" in instructions
    if skill == "adopt-repo":
        assert 'read-screen --account "$ACCOUNT" --workspace "$DIR"' in instructions
        assert 'start-terminal --agent claude --account "$ACCOUNT" --workspace "$DIR"' in instructions
for tools in (["codex"], ["claude"], ["codex", "claude"]):
    home = Path(sys.argv[2]) / ("new " + " ".join(tools))
    home.mkdir()
    bin = home / "bin"
    bin.mkdir()
    env = {"HOME": str(home), "PATH": str(bin),
           "CLAUDE_CONFIG_DIR": str(home / ".claude"), "ZEROE_AGENTIC_DIR": str(home / ".zeroe-agentic")}
    def stub(name, body):
        path = bin / name
        path.write_text("#!/bin/sh\n" + body + "\n")
        path.chmod(0o755)

    def run(*args, cwd=home, codes=(0,)):
        r = subprocess.run(args, capture_output=True, text=True, env=env, cwd=cwd)
        assert r.returncode in codes, (args, r.returncode, r.stdout[-800:], r.stderr[-500:])
        return r.stdout

    def helper(name, *args, **kwargs):
        return run(sys.executable, "-I", "-B", str(kit / "skills" / name), *args, **kwargs)

    for name in ("git", "mkdir", "chmod", "cp", "cat"):
        (bin / name).symlink_to(shutil.which(name))
    for name, msg in (("gh", "logged in"), ("fdesetup", "FileVault is On"),
                      ("sysadminctl", "screenLock delay is immediate"), ("node", "v24.0"), ("bash", "no hooks")):
        stub(name, "echo " + shlex.quote(msg))
    stub("defaults", "cat " + shlex.quote(str(Path(sys.argv[2]) / "findmy-starter.plist")))
    import plistlib
    (Path(sys.argv[2]) / "findmy-starter.plist").write_bytes(plistlib.dumps({"Accounts":[
        {"Services":[{"Name":"FIND_MY_MAC", "Enabled":True}]}]}))
    stub("npm", """mkdir -p node_modules/.bin
echo '#!/bin/sh' > node_modules/.bin/jscpd
echo 'echo 5.4.3' >> node_modules/.bin/jscpd
chmod +x node_modules/.bin/jscpd""")
    stub("orca", """case "$*" in
"orchestration run-current --environment local --json") echo '{"ok":true,"result":{"runId":"run_first"}}';;
*) echo unexpected >> "$HOME/orca-writes"; exit 9;;
esac""")
    welcome = "zeroe-start/2026-12-12-mac-check.py"
    setup = "setup-mac/2026-12-13-setup-mac.py"
    if "codex" in tools:
        account = home / "Library/Application Support/orca/codex-accounts/newcomer/home"
        account.mkdir(parents=True)
        env["CODEX_HOME"] = str(account)
        plugins = home / ".codex/plugins"
        plugins.mkdir(parents=True)
        (account / "plugins").symlink_to(plugins)
        stub("codex", """case "$1" in
--version) echo codex-cli;;
login) echo 'Logged in using ChatGPT';;
plugin) test "$2" = list || { echo unexpected >> "$HOME/reinstall"; exit 9; }
test -L "$CODEX_HOME/plugins" && cat "$CODEX_HOME/plugins/plugins.json";;
esac""")
        # First visit before installation. Simulate the owner's shell step by
        # changing only the fixture listing, then recheck in fresh processes.
        (plugins / "plugins.json").write_text('{"installed":[]}')
        missing = json.loads(helper(welcome, "--json", codes=(1,)))
        assert any(r["name"] == "Codex kit" and r["status"] == "missing" for r in missing["checks"])
        assert not (home / ".orca").exists()
        (plugins / "plugins.json").write_text(json.dumps({"installed":[{"pluginId":"zeroe-agentic@zeroe","enabled":True}]}))
    if "claude" in tools:
        stub("claude", """case "$1" in
--version) echo Claude;;
auth) echo '{"loggedIn":true}';;
esac""")
        plugins = home / ".claude/plugins"
        plugins.mkdir(parents=True)
        (plugins / "installed_plugins.json").write_text(json.dumps({"plugins":{"zeroe-agentic@zeroe":[{"version":"abcd1234abcd"}]}}))
    state = "coordinate/2026-12-06-round-state.py"
    repo = home / "app"
    for first in (True, False):
        rows = {r["name"]:r for r in json.loads(helper(welcome, "--json"))["checks"]}
        assert ("Codex kit" in rows) == ("codex" in tools) and ("The kit" in rows) == ("claude" in tools)
        steps = json.loads(helper(setup, "--starter", "--recheck", "--json", codes=(0,1)))["steps"]
        todo = [s["id"] for s in steps if s["status"] != "done"]
        assert set(todo) == ({"jscpd","secrets"} if first else set()), (tools, todo)
        for step in todo:
            helper(setup, "--starter", "--apply", step)
        helper(setup, "--starter", "--recheck")
        assert not (home / "reinstall").exists() and not (home / "orca-writes").exists()
        assert not (home / ".orca/bots").exists()
        assert not (home / ".zeroe-agentic/profile.json").exists()
        if first:
            shutil.copytree(kit / "templates/project", repo)
            run("git", "init", "-b", "main", cwd=repo)
            run("git", "remote", "add", "origin", "https://github.com/example/app.git", cwd=repo)
            project = (kit / "skills/new-project/SKILL.md").read_text()
            assert "Never recreate a project" in project and "On owner request only" in project
            assert "private Home" in (repo / "CLAUDE.md").read_text()
            assert (repo / "AGENTS.md").exists() and list((repo / ".github/workflows").glob("*.yml"))
            (repo / ".ledger").mkdir(exist_ok=True)
            (repo / ".ledger/ledger.json").write_text('{"prefix":"APP","tier":"full","session":0,"mirror":{"adapter":"none"}}')
            helper(state, "init", "run_first", "--repo", "example/app", "--repo-path", str(repo), "--branch-style", "ledger")
            ledger = "zeroe-ledger/2026-12-06-zeroe-ledger.py"
            task = json.loads(helper(ledger, "reserve", "intro", "describe-app", "--offline", "--repo-key", "demo", "--json", cwd=repo))
            run("git", "checkout", "-b", task["branch"], cwd=repo)
            helper(ledger, "check-branch", cwd=repo)
            with (repo / "README.md").open("a") as f:
                f.write("\nA small project for practising the loop.\n")
            # Simulate one binding already made by the loop. Setup only verifies it.
            helper(state, "project-chat", "run_first", "--repo", "example/app",
                   "--repo-path", str(repo), "--chat", "chat_first", "--register", cwd=repo)
        # A stale Home after restart cannot inherit authority.
        helper(state, "project-chat", "run_first", "--repo", "example/app",
               "--repo-path", str(repo), "--chat", "changed_home", codes=(3,), cwd=repo)
        route = helper(state, "project-chat", "run_first", "--repo", "example/app",
                       "--repo-path", str(repo), "--chat", "chat_first", cwd=repo)
        assert json.loads(route) == {"run":"run_first","repo":"example/app","chat":"chat_first"}
        assert json.loads(helper(state, "runs"))["runs"] == [{"repo":"example/app","run":"run_first"}]
        assert (repo / "README.md").read_text().count("A small project for practising the loop.") == 1
    if "codex" in tools:
        (home / ".codex/plugins/plugins.json").write_text('{"installed":[{"pluginId":"zeroe-agentic@zeroe","enabled":false}]}')
        missing = json.loads(helper(welcome, "--json", codes=(1,)))
        assert not missing["ready"]
        fix = next(row["fix"] for row in missing["checks"] if row["name"] == "Codex kit")
        assert "account shell" in fix and "including bots" in fix and "plugin add" not in fix
    print("Newcomer and repeat setup passed for", *tools)
PY
if [ "$?" = 0 ]; then ok; else bad "new and repeat setup"; fi

echo "bots: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
