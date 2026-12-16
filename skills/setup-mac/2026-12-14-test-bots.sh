#!/bin/sh
# Tests the kit's bots script (2026-12-14-bots.py, decision 111) on a stand-in orca.
# Every run gets a temporary ORCA_BOTS_DIR, ZEROE_AGENTIC_DIR and HOME, so nothing reaches the real
# ~/.orca/bots or the real profile. The stand-in orca answers 'bot list --json' from $T/bots.json,
# fails when $T/orca-fails exists, and logs every call.
HERE=$(cd "$(dirname "$0")" && pwd -P)
SCRIPT="$HERE/2026-12-14-bots.py"
DEFS="$HERE/../../bots/2026-12-14-bots.json"
PY=$(command -v python3) || { echo "python3 not found"; exit 1; }
T=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-bots-test.XXXXXX") || exit 1
T=$(cd "$T" && pwd -P)
trap 'rm -rf "$T"' EXIT
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
check() { if eval "$2"; then ok; else bad "$1"; fi; }
sum() { find "$1" -type f -exec cksum {} + 2>/dev/null | sort; }

mkdir -p "$T/bin" "$T/home"
printf '#!/bin/sh\necho "orca $*" >> "%s/orca.log"\n[ -e "%s/orca-fails" ] && { echo "no Orca" >&2; exit 1; }\ncat "%s/bots.json"\n' "$T" "$T" "$T" > "$T/bin/orca"
chmod +x "$T/bin/orca"
export PATH="$T/bin:$PATH" HOME="$T/home" ORCA_BOTS_DIR="$T/bots" ZEROE_AGENTIC_DIR="$T/za"
run() { "$PY" -I "$SCRIPT" "$@" > "$T/out" 2> "$T/err"; }
has() { grep -qF -- "$1" "$T/out"; }
setbots() { printf '%s\n' "$1" > "$T/bots.json"; }
purpose() { "$PY" -I -c 'import json,sys; print([b for b in json.load(open(sys.argv[1]))["bots"] if b["name"]==sys.argv[2]][0]["purpose"])' "$DEFS" "$1"; }
accepted_card() { "$PY" -I -c '
import json, sys

with open(sys.argv[1]) as f:
    bot = next(b for b in json.load(f)["bots"] if b["name"] == sys.argv[2])
print("""# {name}

{purpose}

## How I work

- Watches: {watches}
- Does: {does}
- Reports: {reports}

## Never

- Change anything (comments, labels, pull requests, posts anywhere but here) until my owner says I can. I start by reading and reporting only.""".format(**bot))
' "$DEFS" "$1"; }
ORCH_PURPOSE=$(purpose orchestrator)

# ----- plan -----
for tool in codex claude; do
  printf '#!/bin/sh\nexit 1\n' > "$T/bin/$tool"
  chmod +x "$T/bin/$tool"
done
setbots '[{"name":"orchestration-test-bot","id":"1","agent":"claude","self":true,"paused":false}]'
run plan; rc=$?
check "plan: exits 0" '[ "$rc" = 0 ]'
check "plan: offers the orchestrator" 'has "orca bot create --offer --name orchestrator --purpose"'
check "plan: offers the knowledge bot" 'has "--offer --name knowledge"'
check "plan: the orchestrator's offer carries its model and effort" 'grep "name orchestrator" "$T/out" | grep -q -- "--agent codex --model gpt-6.3-astra --effort medium"'
check "plan: the knowledge offer carries Sonnet" 'grep "name knowledge" "$T/out" | grep -q -- "--model claude-sonnet-5-5"'
check "plan: offers no project manager without --project" '! has "project-manager" && ! has "pm-"'
check "plan: the offer line parses as one shell command with the purpose whole" '[ "$(grep "name orchestrator" "$T/out" | "$PY" -I -c "import shlex,sys; a=shlex.split(sys.stdin.read()); print(a[a.index(\"--purpose\")+1])")" = "$ORCH_PURPOSE" ]'
check "plan: asked Orca with bot list --json" 'grep -qx "orca bot list --json" "$T/orca.log"'
setbots '{"bots":[{"name":"orchestrator"},{"name":"knowledge"}]}'
run plan; rc=$?
check "plan: none missing says so" '[ "$rc" = 0 ] && has "No kit bot is missing"'
check "plan: no offer for an existing bot" '! has "--offer"'
setbots '[{"name":"knowledge"}]'
run plan
check "plan: offers only the missing one" 'has "--name orchestrator" && ! has "--name knowledge"'
run plan --project someone/booking-app; rc=$?
check "legacy project option gives guidance only" '[ "$rc" = 0 ] && has "No project bot is needed" && ! has "--offer"'
check "plan --project: no fixed bot offered" '! has "--name orchestrator"'
setbots '[{"name":"pm-booking-app"}]'
run plan --project someone/booking-app
check "plan --project: an existing manager is not offered" '! has "--offer"'

run plan --agent claude
check "Claude override picks the matching model" 'has "--agent claude --model claude-opus-5-5"'
run plan --agent codex
check "Codex knowledge override picks its model" 'has "--name knowledge" && has "--agent codex --model gpt-6.3-astra"'
setbots '[{"name":"orchestrator","agent":"claude"},{"name":"knowledge","agent":"claude"},{"name":"pm-booking-app","agent":"codex"}]'
run plan --agent codex
check "existing shared bots keep Claude even with a Codex preference" 'has "exists: orchestrator (claude)" && has "exists: knowledge (claude)" && has "Keep this bot on claude" && ! has "--offer" && ! has "replacement"'
check "setup explains owner removal and preserves the manager" 'has "pm-booking-app" && has "no longer needed" && has "Only the owner" && ! has "--offer"'
# ----- install -----
mkdir -p "$T/bots/orchestrator" "$T/bots/knowledge" "$T/bots/pm-booking-app" "$T/bots/stranger"
printf '%s\n' "$ORCH_PURPOSE" > "$T/bots/orchestrator/SOUL.md"
printf '# knowledge\n\nDescribe knowledge here: what it is for, how it talks, and what it must never do.\n' > "$T/bots/knowledge/SOUL.md"
printf 'My own manager, edited by hand.\n' > "$T/bots/pm-booking-app/SOUL.md"
printf 'not a kit bot\n' > "$T/bots/stranger/SOUL.md"
cp "$T/bots/pm-booking-app/SOUL.md" "$T/pm-before"
setbots '[{"name":"orchestrator"},{"name":"knowledge"},{"name":"pm-booking-app"},{"name":"stranger"}]'
before=$(sum "$T/bots")
run install --dry-run; rc=$?
check "install --dry-run: exits 0" '[ "$rc" = 0 ]'
check "install --dry-run: writes nothing" '[ "$(sum "$T/bots")" = "$before" ]'
check "install --dry-run: says what it would write" 'has "would write: orchestrator" && has "would write: knowledge"'
check "install --dry-run: ignores the legacy bot" '! has "pm-booking-app"'
run install; rc=$?
check "install: exits 0" '[ "$rc" = 0 ]'
check "install: writes the fresh bot from its card (purpose first line)" 'grep -q "^# Orchestrator" "$T/bots/orchestrator/SOUL.md"'
check "install: the written SOUL keeps the purpose as its first line" '[ "$(head -1 "$T/bots/orchestrator/SOUL.md")" = "$ORCH_PURPOSE" ]'
check "install: writes over Orca's blank template" 'grep -q "^# Knowledge bot" "$T/bots/knowledge/SOUL.md"'
check "install: one marker line naming the kit bot" '[ "$(grep -c "^<!-- zeroe-agentic bot: orchestrator, kit " "$T/bots/orchestrator/SOUL.md")" = 1 ]'
check "install: leaves the hand-edited SOUL alone" 'cmp -s "$T/pm-before" "$T/bots/pm-booking-app/SOUL.md"'
check "install: does not propose a legacy refresh" '! has "pm-booking-app"'
check "install: never touches a bot that is not a kit bot" '[ "$(cat "$T/bots/stranger/SOUL.md")" = "not a kit bot" ] && ! has stranger'
# Only an unchanged kit-marked SOUL from an older kit is updated
setbots '[{"name":"orchestrator","agent":"claude"},{"name":"knowledge","agent":"claude"},{"name":"pm-booking-app","agent":"codex"}]'
printf 'Keep these notes.\n' > "$T/bots/orchestrator/MEMORY.md"
soul="$T/bots/orchestrator/SOUL.md"
cp "$soul" "$T/clean"
sed 's/# Orchestrator/# Custom orchestrator/' "$T/clean" > "$soul"
run install
check "marked local edits survive" 'has "left: orchestrator" && grep -q "^# Custom orchestrator" "$soul"'
sed 's/, kit [^.]*\. Setup/, kit old. Setup/' "$T/clean" > "$soul"
run install
check "install: updates a kit-marked SOUL" 'has "update: orchestrator" && grep -q "^# Orchestrator" "$T/bots/orchestrator/SOUL.md"'
check "refresh only reads the bot list and preserves memory" '! grep -vqx "orca bot list --json" "$T/orca.log" && grep -qx "Keep these notes." "$T/bots/orchestrator/MEMORY.md"'
run install
check "install: a second run writes nothing new" 'has "current: orchestrator" && has "current: knowledge"'
sed '/^<!-- zeroe-agentic bot:/d' "$T/bots/orchestrator/SOUL.md" > "$T/opt-out"
printf 'Keep my changes.\n' >> "$T/opt-out"
cp "$T/opt-out" "$T/bots/orchestrator/SOUL.md"
run install
check "removing the marker preserves edits below the card purpose" 'has "left: orchestrator" && cmp -s "$T/opt-out" "$T/bots/orchestrator/SOUL.md"'
# Even a kit-marked legacy file is outside install, including old project commands.
printf '<!-- zeroe-agentic bot: project-manager, kit old. keep -->\n' > "$T/bots/pm-booking-app/SOUL.md"
cp "$T/bots/pm-booking-app/SOUL.md" "$T/pm-before"
run install
run install --project someone/booking-app
check "marked manager preserved" 'cmp -s "$T/pm-before" "$T/bots/pm-booking-app/SOUL.md"'
mv "$T/bots/knowledge" "$T/absent"
run install
check "install: a listed bot with no folder is skipped" 'has "skip: knowledge"'
mv "$T/absent" "$T/bots/knowledge"

# Accepted cards use the bot's name as the heading.
accepted_card orchestrator > "$T/orchestrator-card"
cp "$T/orchestrator-card" "$T/bots/orchestrator/SOUL.md"
accepted_card knowledge > "$T/bots/knowledge/SOUL.md"
run install; rc=$?
check "install: replaces the accepted orchestrator card" '[ "$rc" = 0 ] && has "write: orchestrator" && grep -q "^<!-- zeroe-agentic bot: orchestrator, kit " "$T/bots/orchestrator/SOUL.md"'
check "install: replaces the accepted knowledge card" '[ "$rc" = 0 ] && has "write: knowledge" && grep -q "^<!-- zeroe-agentic bot: knowledge, kit " "$T/bots/knowledge/SOUL.md"'

sed '/^- Watches:/s/$/!/' "$T/orchestrator-card" > "$T/edited-card"
cp "$T/edited-card" "$T/bots/orchestrator/SOUL.md"
run install; rc=$?
check "install: preserves a one-character edit to Watches" '[ "$rc" = 0 ] && has "left: orchestrator" && cmp -s "$T/edited-card" "$T/bots/orchestrator/SOUL.md"'

cp "$T/orchestrator-card" "$T/edited-card"
printf '\nOwner note.\n' >> "$T/edited-card"
cp "$T/edited-card" "$T/bots/orchestrator/SOUL.md"
run install; rc=$?
check "install: preserves an owner note after a complete card" '[ "$rc" = 0 ] && has "left: orchestrator" && cmp -s "$T/edited-card" "$T/bots/orchestrator/SOUL.md"'

# ----- trust -----
mkdir -p "$T/za"
printf '{\n  "owner": {"name": "the owner"},\n  "limits": {"maxWorkers": 2},\n  "trustedBots": ["mine"]\n}\n' > "$T/za/profile.json"
setbots '[{"name":"orchestrator"},{"name":"knowledge"},{"name":"stranger"},{"name":"pm-booking-app"}]'
cp "$T/za/profile.json" "$T/profile-before"
run trust --dry-run; rc=$?
check "trust --dry-run: exits 0 and changes nothing" '[ "$rc" = 0 ] && cmp -s "$T/profile-before" "$T/za/profile.json" && has "would trust: orchestrator"'
run trust; rc=$?
check "trust: exits 0" '[ "$rc" = 0 ]'
tb() { "$PY" -I -c 'import json,sys; print(" ".join(json.load(open(sys.argv[1]))["trustedBots"]))' "$T/za/profile.json"; }
keys() { "$PY" -I -c 'import json,sys; print(" ".join(json.load(open(sys.argv[1]))))' "$T/za/profile.json"; }
check "trust: adds the kit bots that exist, after the owner's own" '[ "$(tb)" = "mine orchestrator knowledge" ]'
check "trust: keeps every other field, in order" '[ "$(keys)" = "owner limits trustedBots" ] && grep -q "\"maxWorkers\": 2" "$T/za/profile.json"'
check "trust: adds no stranger and no unasked project manager" '! tb | grep -q "stranger\|pm-"'
cp "$T/za/profile.json" "$T/profile-after"
run trust
check "trust: a second run is a no-op" 'cmp -s "$T/profile-after" "$T/za/profile.json" && has "No change"'
run trust --project someone/booking-app
check "trust --project: never trusts a manager" 'cmp -s "$T/profile-after" "$T/za/profile.json"'
printf '{"trustedBots":["pm-booking-app"]}\n' > "$T/za/profile.json"
run trust
check "trust keeps old entries" '[ "$(tb)" = "pm-booking-app orchestrator knowledge" ]'
setbots '[{"name":"knowledge"}]'
printf '{"setupRepo":{"repo":"example/setup"}}\n' > "$T/za/profile.json"
run trust
check "trust is local even with setupRepo" 'has "local profile" && ! has "pull request" && [ "$(tb)" = "knowledge" ]'
rm "$T/za/profile.json"
run trust
check "trust: a missing profile is made with only trustedBots" '[ "$(keys)" = "trustedBots" ] && [ "$(tb)" = "knowledge" ] && has "not trusted: orchestrator"'
check "trust: no temporary file is left" '[ "$(ls -A "$T/za")" = "profile.json" ]'

# ----- errors: exit non-zero, change nothing -----
setbots '[{"name":"orchestrator"},{"name":"knowledge"}]'
printf '{"trustedBots": []}\n' > "$T/za/profile.json"
snap() { echo "$(sum "$T/bots")$(sum "$T/za")"; }
before=$(snap)
"$PY" -I "$SCRIPT" --definitions "$T/none.json" plan > /dev/null 2> "$T/err"; rc=$?
check "error: a missing definitions file exits 2" '[ "$rc" = 2 ] && grep -q "missing" "$T/err"'
printf '{ not json' > "$T/bad.json"
"$PY" -I "$SCRIPT" --definitions "$T/bad.json" install > /dev/null 2> "$T/err"; rc=$?
check "error: an unreadable definitions file exits 2" '[ "$rc" = 2 ] && grep -q "not valid JSON" "$T/err"'
mkdir -p "$T/d/bots/x"
printf 'soul\n' > "$T/d/bots/x/SOUL.md"
printf '{"bots":[{"name":"../evil","purpose":"p","watches":"w","does":"d","reports":"r","agent":"claude","model":"m","effort":"medium","soul":"bots/x/SOUL.md"}]}\n' > "$T/d/bots/defs.json"
"$PY" -I "$SCRIPT" --definitions "$T/d/bots/defs.json" trust > /dev/null 2> "$T/err"; rc=$?
check "error: a bot name that is not a plain name exits 2" '[ "$rc" = 2 ] && grep -q "not a plain bot name" "$T/err"'
run plan --project 'someone/bad name'; rc=$?
check "error: a bad --project exits 2" '[ "$rc" = 2 ]'
touch "$T/orca-fails"
for c in plan install trust; do
  run "$c"; rc=$?
  check "error: Orca not answering, $c exits 3" '[ "$rc" = 3 ] && grep -q "Orca did not answer" "$T/err"'
done
rm "$T/orca-fails"
printf 'not json at all\n' > "$T/bots.json"
run install; rc=$?
check "error: an Orca answer that is not JSON exits 3" '[ "$rc" = 3 ]'
setbots '[{"name":"orchestrator"}]'
printf '[1, 2]\n' > "$T/za/profile.json"
cp "$T/za/profile.json" "$T/za-bad"
run trust; rc=$?
check "error: a profile that is not an object exits 4" '[ "$rc" = 4 ] && cmp -s "$T/za-bad" "$T/za/profile.json"'
printf '{"trustedBots": []}\n' > "$T/za/profile.json"
check "errors changed nothing in the bots or profile folders" '[ "$(snap)" = "$before" ]'
"$PY" -I "$SCRIPT" > /dev/null 2>&1; rc=$?
check "no command exits 2" '[ "$rc" = 2 ]'

# ----- the real definitions -----
check "definitions: the orchestrator SOUL is under 50 lines" '[ "$(wc -l < "$HERE/../../bots/orchestrator/SOUL.md")" -lt 50 ]'
check "definitions: each kit SOUL named exists" '"$PY" -I -c "import json,os,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if all(os.path.isfile(os.path.join(sys.argv[2], b[\"soul\"])) for b in d[\"bots\"]) else 1)" "$DEFS" "$HERE/../.."'

# Three new users. Install metadata, card acceptance, sign-ins and Mac probes are fixtures.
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
assert setup_text.count("#only-get-pinged-when-you-are-needed") == 2
for switch in ("Agent task complete** off", "Terminal bell** off", "Agent needs input** on"):
    assert switch in setup_text
assert "item list --here --all" in setup_text and "--option 'None'" in setup_text
for skill in ("new-project", "adopt-repo"):
    instructions = (kit / "skills" / skill / "SKILL.md").read_text()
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
"bot list --json") cat "$HOME/list.json";;
"orchestration run-current --environment local --json") echo '{"ok":true,"result":{"runId":"run_first"}}';;
*) exit 9;;
esac""")
    listing = home / "list.json"
    listing.write_text("[]")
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
plugin) test -L "$CODEX_HOME/plugins" && cat "$CODEX_HOME/plugins/plugins.json";;
esac""")
        (plugins / "plugins.json").write_text(json.dumps({"installed":[{"pluginId":"zeroe-agentic@zeroe","enabled":True}]}))
    if "claude" in tools:
        stub("claude", """case "$1" in
--version) echo Claude;;
auth) echo '{"loggedIn":true}';;
esac""")
        plugins = home / ".claude/plugins"
        plugins.mkdir(parents=True)
        (plugins / "installed_plugins.json").write_text(json.dumps({"plugins":{"zeroe-agentic@zeroe":[{"version":"abcd1234abcd"}]}}))
    welcome = "zeroe-start/2026-12-12-mac-check.py"
    setup = "setup-mac/2026-12-13-setup-mac.py"
    bots = "setup-mac/2026-12-14-bots.py"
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
        plan = helper(bots, "plan")
        offers = [shlex.split(line) for line in plan.splitlines() if line.startswith("orca bot create ")]
        assert len(offers) == (2 if first else 0)
        for offer in offers:
            name = offer[offer.index("--name")+1]
            agent = offer[offer.index("--agent")+1]
            assert agent == ("claude" if name == "knowledge" and "claude" in tools else tools[0])
            assert offer[offer.index("--model")+1].startswith("gpt-" if agent == "codex" else "claude-")
            listing.write_text(json.dumps(json.loads(listing.read_text()) + [{"name":name,"agent":agent}]))
            (home / ".orca/bots" / name).mkdir(parents=True)
        assert "No kit bot is missing" in helper(bots, "plan")
        installed = helper(bots, "install", "--shared")
        trusted = helper(bots, "trust")
        if not first:
            assert "write:" not in installed and "update:" not in installed and "No change" in trusted
        assert len(list((home / ".orca/bots").glob("*/SOUL.md"))) == 2
        assert json.loads((home / ".zeroe-agentic/profile.json").read_text())["trustedBots"] == ["orchestrator","knowledge"]
        if first:
            shutil.copytree(kit / "templates/project", repo)
            run("git", "init", "-b", "main", cwd=repo)
            run("git", "remote", "add", "origin", "https://github.com/example/app.git", cwd=repo)
            project = (kit / "skills/new-project/SKILL.md").read_text()
            assert "#set-up-the-project-run-and-chat" in project and "Create no bot" in project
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
        route = helper(state, "project-chat", "run_first", "--repo", "example/app",
                       "--repo-path", str(repo), "--chat", "chat_first", "--register", cwd=repo)
        assert json.loads(route) == {"run":"run_first","repo":"example/app","chat":"chat_first"}
        assert json.loads(helper(state, "runs"))["runs"] == [{"repo":"example/app","run":"run_first"}]
        assert (repo / "README.md").read_text().count("A small project for practising the loop.") == 1
    if "codex" in tools:
        (home / ".codex/plugins/plugins.json").write_text('{"installed":[{"pluginId":"zeroe-agentic@zeroe","enabled":false}]}')
        assert not json.loads(helper(welcome, "--json", codes=(1,)))["ready"]
    print("Newcomer and repeat setup passed for", *tools)
PY
if [ "$?" = 0 ]; then ok; else bad "new and repeat setup"; fi

echo "bots: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
