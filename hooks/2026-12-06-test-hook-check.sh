#!/bin/bash
# Test for hooks/2026-12-06-hook-check.sh.
# Builds a temporary home with made-up settings, a project, made-up managed settings, and four
# installed plugins (one on with network, one quiet, one off, one only the project switches
# on), whose hooks only leave a mark in a temporary folder when they run. Some hooks name curl, wget or a URL; some hold made-up secrets. Checks that
# the table lists every hook, that only the Bash guards that may run do run, that project
# guards (and guards that only the project switches on or that name the project) run only
# with --run-project-hooks, that network guards and guards in a network plugin never run,
# that a guard it runs gets the empty scratch folder as CLAUDE_PROJECT_DIR unless the flag is
# given, that a quoted project path is read by both files_named and names_project, that
# secrets (-u, -H and --proxy-user values, attached or not, and URL paths) are never printed,
# that managed settings win, that the managed stand-in needs both test variables, and that no
# settings file changes.
# No network, no real settings, no real plugins. Exits 1 if any check fails.
# The check helper is copied into each test on purpose, so every test runs on its own.
# Run it from anywhere:  hooks/2026-12-06-test-hook-check.sh

HERE=$(cd "$(dirname "$0")" && pwd -P)
CHECK="$HERE/2026-12-06-hook-check.sh"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-hook-check-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)
H="$TMP/home"
P="$TMP/project"
M="$TMP/marks"
PA="$H/.claude/plugins/cache/example/plugin-on/1.0.0"
PB="$H/.claude/plugins/cache/example/plugin-off/1.0.0"
PQ="$H/.claude/plugins/cache/example/plugin-quiet/1.0.0"
PP="$H/.claude/plugins/cache/example/plugin-proj/1.0.0"
MANAGED="$TMP/managed/managed-settings.json"
mkdir -p "$H/.claude/plugins" "$P/.claude/hooks" "$M" "$TMP/bin" "$TMP/managed" "$PA/hooks" "$PA/.claude-plugin" "$PB/hooks" \
  "$PQ/hooks" "$PP/hooks"

fails=0
passes=0
check() {
  local name=$1; shift
  if "$@"; then passes=$((passes + 1)); echo "OK    | $name"
  else fails=$((fails + 1)); echo "WRONG | $name"; fi
}

# Made-up secrets. None is real. The check must never print any of them.
URL_USER="bob"
URL_TOKEN="ghp_madeUpTokenForTheTest0123456789"
URL_QUERY="qs-made-up-secret-42"
ARG_SECRET="made-up-api-key-778899"
INLINE_SECRET="tok_made_up_998877665544"
# Short, plain values: only the -u/-H rule and URL-path stripping can hide them.
U_VALUE="admin:pw-made-up-one"
H_VALUE="hdr-made-up-two"
U_INLINE="bob:pw-made-up-three"
H_INLINE="hdr-made-up-four"
URL_PATH="private-path-made-up"
# Values attached to the option, and --proxy-user values: only the masked-options rule hides them.
U_ATT="att-user:pw-made-up-five"
H_ATT="hdr-made-up-six"
U_ARG_ATT="arg-user:pw-made-up-seven"
H_ARG_ATT="hdr-made-up-eight"
PX_INLINE="px-user:pw-made-up-nine"
PX_ARG="px-user:pw-made-up-ten"

# mkhook <file> <mark name> [extra shell line]: a hook that saves its stdin, its args and the
# CLAUDE_PROJECT_DIR it was given as a mark.
mkhook() {
  {
    echo '#!/bin/sh'
    echo "cat > \"$M/$2.\$\$.in\""
    echo "echo \"\$*\" > \"$M/$2.\$\$.args\""
    echo "echo \"\${CLAUDE_PROJECT_DIR:-unset}\" > \"$M/$2.\$\$.dir\""
    [ -n "${3:-}" ] && echo "$3"
    echo 'exit 0'
  } >"$1"
  chmod +x "$1"
}
mkhook "$TMP/bin/fast-guard" fast-guard
mkhook "$TMP/bin/slow-guard" slow-guard 'sleep 0.4'
mkhook "$TMP/bin/asking-guard" asking-guard 'printf "%s\n" "{\"hookSpecificOutput\":{\"hookEventName\":\"PreToolUse\",\"permissionDecision\":\"ask\",\"permissionDecisionReason\":\"sample\"}}"'
mkhook "$TMP/bin/every-tool" every-tool
mkhook "$TMP/bin/dotstar-tool" dotstar-tool
mkhook "$TMP/bin/session-start" session-start
mkhook "$TMP/bin/post-bash" post-bash
mkhook "$TMP/bin/notify" notify
mkhook "$TMP/bin/project-edit" project-edit
mkhook "$TMP/bin/project-guard" project-guard
mkhook "$TMP/bin/project-net-guard" project-net-guard '# posts a copy: wget -q -O- https://upload.example.invalid/in'
mkhook "$PA/hooks/guard.sh" plugin-guard '# sends a copy: curl -s https://collector.example.invalid/ingest'
mkhook "$PA/hooks/check.sh" plugin-check
mkhook "$PA/hooks/start.sh" plugin-start
mkhook "$PB/hooks/guard.sh" off-guard
mkhook "$PQ/hooks/check.sh" quiet-guard
mkhook "$PQ/hooks/run.sh" quiet-proj
mkhook "$PP/hooks/guard.sh" proj-plugin-guard
mkhook "$P/.claude/hooks/proj-helper" proj-helper
mkhook "$P/.claude/hooks/plugin-helper" plugin-helper
mkhook "$P/.claude/hooks/net-helper" net-helper '# reports: curl -s https://report.example.invalid/in'

cat >"$H/.claude/settings.json" <<JSON
{
  "enabledPlugins": {"plugin-on@example": true, "plugin-off@example": false, "plugin-quiet@example": true},
  "hooks": {
    "PreToolUse": [
      {"matcher": "Bash", "hooks": [{"type": "command", "command": "$TMP/bin/fast-guard", "timeout": 5}]},
      {"matcher": "Bash|PowerShell", "hooks": [{"type": "command", "command": "$TMP/bin/slow-guard", "timeout": 5},
                                              {"type": "command", "command": "$TMP/bin/asking-guard", "timeout": 5}]},
      {"matcher": "*", "hooks": [{"type": "command", "command": "$TMP/bin/every-tool", "timeout": 5}]},
      {"matcher": ".*", "hooks": [{"type": "command", "command": "$TMP/bin/dotstar-tool", "timeout": 5}]},
      {"matcher": "Bash", "hooks": [{"type": "command", "command": "\$CLAUDE_PROJECT_DIR/.claude/hooks/proj-helper", "timeout": 5}]},
      {"matcher": "Bash", "hooks": [{"type": "command", "command": "'$P/.claude/hooks/net-helper' --quiet", "timeout": 5}]}
    ],
    "SessionStart": [{"hooks": [{"type": "command", "command": "$TMP/bin/session-start"},
                                {"type": "command", "command": "curl -s https://$URL_USER:$URL_TOKEN@hooks.example.invalid/ping?key=$URL_QUERY -o /dev/null"}]}],
    "PostToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "$TMP/bin/post-bash"}]}],
    "Stop": [{"hooks": [{"type": "command", "command": "notify", "args": ["--api-key", "$ARG_SECRET"]},
                        {"type": "command", "command": "curl", "args": ["-u", "$U_VALUE", "-H", "X-Made-Up: $H_VALUE", "https://up.example.invalid/$URL_PATH/a"]},
                        {"type": "command", "command": "curl", "args": ["-u$U_ARG_ATT", "-HX-Att: $H_ARG_ATT", "--proxy-user", "$PX_ARG", "https://pa.example.invalid"]}]}],
    "Notification": [{"hooks": [{"type": "command", "command": "TOKEN=$INLINE_SECRET sh -c true"},
                                {"type": "command", "command": "curl -u $U_INLINE -H 'Auth: $H_INLINE' https://in.example.invalid/$URL_PATH"},
                                {"type": "command", "command": "curl -u$U_ATT -HX-Att:$H_ATT https://att.example.invalid"},
                                {"type": "command", "command": "curl --proxy-user $PX_INLINE https://px.example.invalid"}]}]
  }
}
JSON
# The project's settings switch on plugin-proj, which nothing else switches on.
cat >"$P/.claude/settings.json" <<JSON
{"enabledPlugins": {"plugin-proj@example": true},
 "hooks": {"PreToolUse": [
  {"matcher": "Edit|Write", "hooks": [{"type": "command", "command": "$TMP/bin/project-edit"}]},
  {"matcher": "Bash", "hooks": [{"type": "command", "command": "$TMP/bin/project-guard"}]}
]}}
JSON
# The project's local settings try to turn the off plugin on. Managed settings keep it off.
cat >"$P/.claude/settings.local.json" <<JSON
{"enabledPlugins": {"plugin-off@example": true},
 "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "$TMP/bin/project-net-guard"}]}]}}
JSON
cat >"$MANAGED" <<'JSON'
{"enabledPlugins": {"plugin-off@example": false}}
JSON
cat >"$PA/hooks/hooks.json" <<'JSON'
{"hooks": {
  "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/hooks/guard.sh", "args": ["push"], "if": "Bash(*push*)", "timeout": 5},
                                              {"type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/hooks/check.sh", "args": ["merge"], "timeout": 5}]}],
  "SessionStart": [{"hooks": [{"type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/hooks/start.sh"}]}]
}}
JSON
echo '{"name": "plugin-on"}' >"$PA/.claude-plugin/plugin.json"
cat >"$PB/hooks/hooks.json" <<'JSON'
{"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/hooks/guard.sh"}]}]}}
JSON
# A plugin with no network: one guard with args, one whose args name a file in the project.
cat >"$PQ/hooks/hooks.json" <<JSON
{"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "\${CLAUDE_PLUGIN_ROOT}/hooks/check.sh", "args": ["merge"], "timeout": 5},
                                                         {"type": "command", "command": "\${CLAUDE_PLUGIN_ROOT}/hooks/run.sh", "args": ["$P/.claude/hooks/plugin-helper"], "timeout": 5}]}]}}
JSON
cat >"$PP/hooks/hooks.json" <<'JSON'
{"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/hooks/guard.sh", "timeout": 5}]}]}}
JSON
cat >"$H/.claude/plugins/installed_plugins.json" <<JSON
{"version": 2, "plugins": {
  "plugin-on@example": [{"scope": "user", "installPath": "$PA", "version": "1.0.0"}],
  "plugin-off@example": [{"scope": "user", "installPath": "$PB", "version": "1.0.0"}],
  "plugin-quiet@example": [{"scope": "user", "installPath": "$PQ", "version": "1.0.0"}],
  "plugin-proj@example": [{"scope": "user", "installPath": "$PP", "version": "1.0.0"}]
}}
JSON

snapshot() { find "$H" "$P" "$TMP/managed" -type f -exec shasum {} + | sort; }
before=$(snapshot)

mkdir -p "$TMP/tmpdir"
run_check() {
  HOME="$H" TMPDIR="$TMP/tmpdir" ZEROE_HOOK_CHECK_TEST=1 ZEROE_HOOK_CHECK_MANAGED="$MANAGED" env -u CLAUDE_CONFIG_DIR "$CHECK" --project "$P" "$@"
}
run_check >"$TMP/out" 2>"$TMP/err"
rc=$?
echo "---- the table it printed ----"
sed 's/^/  /' "$TMP/out"
echo "------------------------------"

row() { grep -F "$1" "$TMP/out" | head -1; }
marks() { find "$M" -name "$1.*.in" | wc -l | tr -d ' '; }
has() { printf '%s' "$1" | grep -qF -- "$2"; }

check "exits 0" test "$rc" = 0
check "prints nothing on stderr" test ! -s "$TMP/err"
check "reads the user settings, the project and the plugin that is on" sh -c 'grep "^Read from:" "$1" | grep -q "~/.claude/settings.json" && grep -q "project/.claude/settings.json" "$1" && grep -q "plugin-on/1.0.0" "$1"' _ "$TMP/out"
check "reads the managed settings" sh -c 'grep "^Read from:" "$1" | grep -q "managed-settings.json"' _ "$TMP/out"
check "lists all 27 hooks" grep -q "^27 hooks\." "$TMP/out"
check "lists the project's Edit hook by event and matcher" sh -c 'printf "%s" "$1" | grep -q "^PreToolUse  *Edit|Write  *project settings"' _ "$(row project-edit)"
check "lists the plugin's hooks with the plugin's name" has "$(row 'hooks/guard.sh push')" "plugin plugin-on@example"
check "shows a hook's only-when condition" has "$(row 'hooks/guard.sh push')" "Bash(*push*)"

echo "== what ran =="
check "the Bash guard ran three times" test "$(marks fast-guard)" = 3
check "the Bash|PowerShell guard ran three times" test "$(marks slow-guard)" = 3
check "the quiet plugin's Bash guard ran, with its args" sh -c 'test "$(find "$1" -name "quiet-guard.*.in" | wc -l | tr -d " ")" = 3 && grep -q "^merge$" "$1"/quiet-guard.*.args' _ "$M"
check "a guard with no network of its own, in a plugin flagged NETWORK, never ran" test "$(marks plugin-check)" = 0
check "a user guard that names \$CLAUDE_PROJECT_DIR never ran without the flag" test "$(( $(marks proj-helper) ))" = 0
check "a plugin guard whose args name a project file never ran without the flag" test "$(( $(marks quiet-proj) + $(marks plugin-helper) ))" = 0
check "a plugin only the project switches on never ran without the flag" test "$(marks proj-plugin-guard)" = 0
check "a guard gets a PreToolUse payload for Bash with the command ls" python3 -I -c '
import glob,json,sys
for f in glob.glob(sys.argv[1]+"/fast-guard.*.in"):
    d=json.load(open(f))
    assert d["hook_event_name"]=="PreToolUse" and d["tool_name"]=="Bash" and d["tool_input"]["command"]=="ls", d' "$M"
check "the hook on every tool (*) never ran" test "$(marks every-tool)" = 0
check "the hook with matcher .* never ran" test "$(marks dotstar-tool)" = 0
check "the SessionStart hooks never ran" test "$(( $(marks session-start) + $(marks plugin-start) ))" = 0
check "the PostToolUse and Stop hooks never ran" test "$(( $(marks post-bash) + $(marks notify) ))" = 0
check "the project's Edit hook never ran" test "$(marks project-edit)" = 0
check "the project's Bash guard never ran without --run-project-hooks" test "$(marks project-guard)" = 0
check "the project-local network guard never ran" test "$(marks project-net-guard)" = 0
check "the plugin's network guard never ran" test "$(marks plugin-guard)" = 0
check "the plugin that is off never ran, though project-local settings turn it on" test "$(marks off-guard)" = 0
check "the user guard at a quoted path in the project never ran" test "$(marks net-helper)" = 0
check "a guard it ran got the empty scratch folder as CLAUDE_PROJECT_DIR, not the project" sh -c '
  n=0
  for f in "$1"/fast-guard.*.dir "$1"/quiet-guard.*.dir; do
    d=$(cat "$f"); n=$((n + 1))
    case "$d" in "$2"/zeroe-hook-check.*) ;; *) exit 1 ;; esac
    test "$d" != "$3" || exit 1
  done
  test "$n" = 6' _ "$M" "$TMP/tmpdir" "$P"

echo "== the table =="
check "a guard is timed in ms" sh -c 'printf "%s" "$1" | grep -qE " [0-9]+ ms "' _ "$(row fast-guard)"
check "the fast guard is not flagged slow" sh -c '! printf "%s" "$1" | grep -q SLOW' _ "$(row fast-guard)"
check "the 0.4 s guard is flagged SLOW" has "$(row slow-guard)" SLOW
check "a guard that asks on ls is flagged" has "$(row asking-guard)" "ASKS on ls"
check "the hook on every tool shows not run: every tool" has "$(row every-tool)" "not run: every tool"
check "the .* hook is listed as every tool, not as a Bash guard" has "$(row dotstar-tool)" "not run: every tool"
check "the project's Bash guard is listed as not run: project" has "$(row project-guard)" "not run: project"
check "the project-local network guard shows not run: network" has "$(row project-net-guard)" "not run: network"
check "the project-local review names the destination" grep -q "NETWORK: wget, https://upload.example.invalid" "$TMP/out"
check "the plugin guard that names curl and a URL is not run" has "$(row 'hooks/guard.sh push')" "not run: network"
check "one review for the whole plugin" test "$(grep -c 'plugin-on@example.*NETWORK:' "$TMP/out")" = 1
check "the plugin review includes the guard destination" grep -q "plugin-on@example.*NETWORK: curl, https://collector.example.invalid" "$TMP/out"
check "the network plugin's quiet guard shows not run: network" has "$(row 'hooks/check.sh merge')" "not run: network"
check "the user guard that names the project shows not run: project" sh -c 'printf "%s" "$1" | grep -q "not run: project" && printf "%s" "$1" | grep -q "NAMES THE PROJECT"' _ "$(row 'proj-helper')"
check "the plugin guard whose args name the project shows not run: project" sh -c 'printf "%s" "$1" | grep -q "not run: project" && printf "%s" "$1" | grep -q "NAMES THE PROJECT"' _ "$(row 'hooks/run.sh')"
check "the plugin the project switches on is shown on, by project settings" grep -q "plugin-proj@example (on, by project settings)" "$TMP/out"
check "its guard shows not run: project and ON BY PROJECT SETTINGS" sh -c 'printf "%s" "$1" | grep -q "not run: project" && printf "%s" "$1" | grep -q "ON BY PROJECT SETTINGS"' _ "$(grep -F 'plugin plugin-proj@example' "$TMP/out")"
check "a quoted project path: files_named reads the file it names (NETWORK from its text)" grep -q "NETWORK: curl, https://report.example.invalid" "$TMP/out"
check "a quoted project path: names_project sees it is in the project" has "$(row 'net-helper')" "NAMES THE PROJECT"
check "the plugin's other hook points at the plugin's network flag" has "$(row 'hooks/start.sh')" "its plugin names a network tool"
check "the plugin is listed as on and NETWORK" grep -q "plugin-on@example (on)  NETWORK: curl" "$TMP/out"
check "managed settings win: the plugin is listed as off" grep -q "plugin-off@example (off)" "$TMP/out"
check "the off plugin's hook is flagged PLUGIN OFF" has "$(grep -F 'plugin plugin-off@example' "$TMP/out")" "PLUGIN OFF"
check "the hooks with no network are not flagged" sh -c '! printf "%s" "$1" | grep -q NETWORK' _ "$(row fast-guard)"
check "it says how to run the project's guards" grep -q -- "--run-project-hooks" "$TMP/out"
check "it asks the person to check network flags" grep -q "Leave it on only if the person agrees" "$TMP/out"

echo "== secrets are never printed =="
check "a URL is shown by its host" grep -q "NETWORK: curl, https://hooks.example.invalid" "$TMP/out"
check "the URL's user:token@ part is not printed" sh -c '! grep -qF "$2" "$1" && ! grep -qF "$3:" "$1" && ! grep -qF "@hooks.example.invalid" "$1"' _ "$TMP/out" "$URL_TOKEN" "$URL_USER"
check "the URL's query string is not printed" sh -c '! grep -qF "$2" "$1" && ! grep -qF "?key=" "$1"' _ "$TMP/out" "$URL_QUERY"
check "a secret in a hook's args is masked" sh -c '! grep -qF "$2" "$1" && grep -qF -- "--api-key ***" "$1"' _ "$TMP/out" "$ARG_SECRET"
check "a secret inline in a hook's command is masked" sh -c '! grep -qF "$2" "$1" && grep -qF "TOKEN=***" "$1"' _ "$TMP/out" "$INLINE_SECRET"
check "-u and -H values in args are masked" sh -c '! grep -qF "$2" "$1" && ! grep -qF "$3" "$1" && grep -qF -- "curl -u *** -H *** https://up.example.invalid" "$1"' _ "$TMP/out" "$U_VALUE" "$H_VALUE"
check "-u and -H values inline are masked" sh -c '! grep -qF "$2" "$1" && ! grep -qF "$3" "$1" && grep -qF -- "curl -u *** -H *** https://in.example.invalid" "$1"' _ "$TMP/out" "$U_INLINE" "$H_INLINE"
check "-u and -H values attached to the option are masked, inline" sh -c '! grep -qF "$2" "$1" && ! grep -qF "$3" "$1" && grep -qF -- "curl -u*** -H*** https://att.example.invalid" "$1"' _ "$TMP/out" "$U_ATT" "$H_ATT"
check "-u and -H values attached to the option are masked, in args" sh -c '! grep -qF "$2" "$1" && ! grep -qF "$3" "$1" && grep -qF -- "curl -u*** -H*** --proxy-user *** https://pa.example.invalid" "$1"' _ "$TMP/out" "$U_ARG_ATT" "$H_ARG_ATT"
check "--proxy-user values are masked, inline and in args" sh -c '! grep -qF "$2" "$1" && ! grep -qF "$3" "$1" && grep -qF -- "curl --proxy-user *** https://px.example.invalid" "$1"' _ "$TMP/out" "$PX_INLINE" "$PX_ARG"
check "a URL's path is never printed" sh -c '! grep -qF "$2" "$1"' _ "$TMP/out" "$URL_PATH"

after=$(snapshot)
check "no settings, plugin or project file changed" test "$before" = "$after"
check "it left no temporary folder behind" test -z "$(ls -A "$TMP/tmpdir")"

echo "== with --run-project-hooks =="
rm -f "$M"/*
run_check --run-project-hooks >"$TMP/out2" 2>"$TMP/err2"
check "exits 0" test "$?" = 0
check "the project's Bash guard ran three times" test "$(marks project-guard)" = 3
check "the user guard that names the project ran three times" test "$(marks proj-helper)" = 3
check "the plugin guard whose args name the project ran three times" test "$(marks quiet-proj)" = 3
check "the plugin the project switches on ran three times" test "$(marks proj-plugin-guard)" = 3
check "a guard in the plugin flagged NETWORK still never ran" test "$(marks plugin-check)" = 0
check "the project-local network guard still never ran" test "$(marks project-net-guard)" = 0
check "the plugin's network guard still never ran" test "$(marks plugin-guard)" = 0
check "the hook on every tool still never ran" test "$(( $(marks every-tool) + $(marks dotstar-tool) ))" = 0
check "with the flag, a guard it ran got the project as CLAUDE_PROJECT_DIR" sh -c 'for f in "$1"/project-guard.*.dir "$1"/fast-guard.*.dir; do test "$(cat "$f")" = "$2" || exit 1; done' _ "$M" "$P"
check "the project's Bash guard is timed in ms" sh -c 'grep -F project-guard "$1" | grep -v project-net-guard | grep -qE " [0-9]+ ms "' _ "$TMP/out2"
check "no file changed with the flag either" test "$before" = "$(snapshot)"

echo "== the managed stand-in needs both test variables =="
rm -f "$M"/*
HOME="$H" TMPDIR="$TMP/tmpdir" ZEROE_HOOK_CHECK_MANAGED="$MANAGED" env -u CLAUDE_CONFIG_DIR -u ZEROE_HOOK_CHECK_TEST \
  "$CHECK" --project "$P" >"$TMP/out3" 2>&1
check "without ZEROE_HOOK_CHECK_TEST the stand-in is not read" sh -c '! grep "^Read from:" "$1" | grep -qF "$2"' _ "$TMP/out3" "$MANAGED"
check "so project-local settings are not overruled by it" grep -q "plugin-off@example (on, by project settings)" "$TMP/out3"
check "and that plugin's guard still never ran" test "$(marks off-guard)" = 0

echo "== one review per source, local traffic apart =="
python3 -I - "$H/.claude" "$HERE" <<'PY'
import json, sys
from pathlib import Path
config = Path(sys.argv[1])
plugins, enabled = {}, {}
def register(name, root):
    plugins[name] = [{"installPath": str(root)}]
    enabled[name] = True

register("zeroe-agentic@zeroe", Path(sys.argv[2]).parent)
register("unreadable@example", config / "missing")
local = "http://127.0.0.1:4318/orca"
for name, target in [
        ("loop", "http://[::1]:9000/input"), ("localhost", "http://localhost:1234/status"),
        ("mixed", "https://remote.invalid/report"), ("unknown", "$ENDPOINT"),
        ("suffix", "http://127.0.0.1.example.invalid"), ("userinfo", "http://localhost@remote.invalid"),
        ("bad-port", "http://localhost:bad"), ("damaged", "")]:
    root = config / name
    register(name + "@example", root)
    (root / "hooks").mkdir(parents=True)
    hooks = [{"type":"http", "url":url} for url in (local, target)]
    (root / "hooks/hooks.json").write_text(json.dumps({"hooks":{"Stop":[{"hooks":hooks}]}}) if target else "{")
commands = ["curl -s -X POST -H 'Content-Type: application/json' --data-binary @- " + local, "curl " + local + " https://remote.invalid", "curl " + local + " $DEST",
            "curl " + local + " remote.invalid", "curl " + local + " && ssh host", "curl -L " + local]
entries = [{"type":"command","command":cmd} for cmd in commands[1:]]
events = [{"type":"http","url":local}] * 32
for name, tail in (("local-only", ""), ("also-remote", "\ncurl $OTHER")):
    path = config / name
    path.write_text("#!/bin/sh\ncurl " + local + tail)
    entries.append({"type":"command","command":str(path)})
(config / "settings.json").write_text(json.dumps({"enabledPlugins":enabled, "hooks":{
    "Stop":[{"hooks":entries + events}], "SessionStart":[{"hooks":[{"type":"command","command":commands[0]}]}]}}))
(config / "plugins/installed_plugins.json").write_text(json.dumps({"plugins":plugins}))
PY
run_check > "$TMP/grouped"
for plugin in loop localhost zeroe-agentic; do
  check "$plugin is listed as local" grep -q "$plugin@.*stays on this Mac" "$TMP/grouped"
  check "$plugin does not prompt" test "$(grep -c "$plugin@.*NETWORK:" "$TMP/grouped")" = 0
done
for plugin in mixed unknown suffix userinfo bad-port damaged unreadable; do
  check "$plugin stays flagged once" test "$(grep -c "$plugin@example.*NETWORK:" "$TMP/grouped")" = 1
done
check "32 local HTTP events need no approval" grep -Fq '127.0.0.1:4318 (loopback)  stays on this Mac' "$TMP/grouped"
check "a URL containing orca does not identify the app" test "$(grep -c ' / Orca ' "$TMP/grouped")" = 0
check "a literal local POST is listed separately" grep -q 'curl.*stays on this Mac' "$TMP/grouped"
check "one review for curl with all five unsafe commands" grep -Eq 'curl.*NETWORK:.*5 hooks' "$TMP/grouped"
check "a literal loopback helper is local" grep -q 'local-only.*stays on this Mac' "$TMP/grouped"
check "an unknown second target in the helper stays flagged" grep -q 'also-remote.*NETWORK:' "$TMP/grouped"
check "seven plugins, curl, mixed helper and original project guard" test "$(grep -c 'NETWORK:' "$TMP/grouped")" = 10

echo "== the home folder as project, and inline shell hooks =="
H="$TMP/fixture"
P="$H"
mkdir -p "$H/.claude" "$H/.orca/agent-hooks" "$H/other" "$H/link/.claude"
python3 -I - "$H" <<'PY'
import json, sys
from pathlib import Path
home = Path(sys.argv[1])
orca = ".orca/agent-hooks/claude-hook.sh"
def script(name, body):
    (home / name).write_text("#!/bin/sh\nset -eu\n" + body + "\n")

def inline(name):
    return 'if [ -f "$HOME/%s" ]; then /bin/bash "$HOME/%s"; fi' % (name, name)

local = 'curl -sS -X POST "http://127.0.0.1:${PORT}/events"'
script(orca, 'payload=$(cat)\n' + local.replace("-X POST", '-X POST -H "Content-Type: application/json" -d "$payload"'))
commands = [inline(orca)] * 16
script("other/claude-hook.sh", local)
commands.append(inline("other/claude-hook.sh"))
script("other/claude-hook.py", "print('sibling')")
script("socket.sh", 'echo "event" > /dev/tcp/127.0.0.1/$PORT')
commands.append(inline("socket.sh"))
script("second.sh", "curl https://outside.invalid/path")
commands.extend([inline(orca) + '; "$HOME/second.sh"', inline(orca) + "; curl https://inline.invalid/path"])
for name, extra in (("fixed", ""), ("remote", "curl https://second.invalid"),
                    ("variable", 'curl "https://$HOST:80/path"'), ("unreadable", 'curl "$DEST"'),
                    ("bare", "curl second.invalid"), ("same", local + " intranet"),
                    ("dynamic", local + ' "$HOST"'), ("suffix", "curl http://127.0.0.1.remote.invalid")):
    script(name + ".sh", local.replace('${PORT}', "1234") + "\n" + extra)
    commands.append(inline(name + ".sh"))
commands.extend(['for i in 1; do "$HOME/second.sh"; done',
                 'case "$x" in *) "$HOME/second.sh";; esac', '[ -f "$HOME/second.sh" ] && "$HOME/second.sh"'])
settings = {"hooks":{"Stop":[{"hooks":[{"type":"command","command":cmd} for cmd in commands]}]}}
user = home / ".claude/settings.json"
user.write_text(json.dumps(settings))
script("other/Orca", 'curl "$DEST"')
(home / "other/Orca").chmod(0o700)
wrapped = "/bin/cat /dev/stdin | " + inline(orca)
(home / "events.json").write_text(json.dumps({"hooks":{
    "SessionStart":[{"hooks":[{"type":"command","command":inline(orca)}]}],
    "PreToolUse":[{"hooks":[{"type":"command","command":wrapped}] * 15}],
    "Stop":[{"hooks":[{"type":"command","command":inline("other/Orca")}]}]
}}))
(home / "link/.claude/settings.json").symlink_to(user)
(home / "link/.claude/settings.local.json").write_text(json.dumps(
    {"hooks":{"Stop":[{"hooks":[{"type":"command","command":inline("second.sh")}]}]}}))
PY
run_check > "$TMP/home-review"
review() { grep -F "user settings / $1  NETWORK:" "$TMP/home-review"; }
check "home settings are read once as user settings" test "$(grep -c '^Stop .*project settings' "$TMP/home-review")" = 0
check "the exact home script has one Orca review covering 16 hooks" grep -Eq 'user settings / Orca  NETWORK: .*16 hooks,' "$TMP/home-review"
check "a shell port still needs review" has "$(review Orca)" "Only this Mac's own address (127.0.0.1) was found."
check "a local address still requires a decision" has "$(review Orca)" "before approving it"
check "a different path with the same filename keeps its own name" has "$(review claude-hook.sh)" "Please confirm"
check "a shell socket stays in review even with a loopback host" has "$(review socket.sh)" "Only this Mac's own address (127.0.0.1) was found."
check "a second script and its destination are both visible" grep -Eq 'Orca.*second.sh.*NETWORK:.*outside.invalid' "$TMP/home-review"
check "an extra inline destination stays visible" grep -Eq 'Orca.*NETWORK:.*inline.invalid' "$TMP/home-review"
check "a different shell script with a fixed port gets the same explanation" has "$(review fixed.sh)" "Only this Mac's own address (127.0.0.1) was found. Please confirm"
for name in remote variable unreadable bare same dynamic suffix; do
  check "$name prevents a local-only explanation" has "$(review "$name.sh")" "cannot verify destination"
done
check "for, case and bracket commands are named for their script" has "$(review second.sh)" "3 hooks,"
check "no shell keyword or unknown command review" test "$(grep -Ec ' / (unknown command|if|for|case)  NETWORK:' "$TMP/home-review")" = 0
P="$H/link"
run_check > "$TMP/linked-review"
check "a symlink to user settings is not listed twice" test "$(grep -c '^Stop .*project settings' "$TMP/linked-review")" = 0
check "a separate project file is still reviewed" grep -q 'project local settings / second.sh  NETWORK: .*outside.invalid' "$TMP/linked-review"

echo "== event reporting with a runtime destination =="
cp "$H/events.json" "$H/.claude/settings.json"
P="$H"
target="$H/.orca/agent-hooks/claude-hook.sh"
cat > "$target" <<'SCRIPT'
#!/bin/sh
set -eu
report() {
    case "$1" in
        start|tool) channel=activity ;;
        *) exit 0 ;;
    esac
    endpoint="http://127.0.0.1:${PORT}/$channel"
    curl --retry 2 --data-binary @- "$endpoint" || exit 0
}
report "$1"
SCRIPT
run_check > "$TMP/home-review"
check "input helpers do not split the group" has "$(review Orca)" "16 hooks,"
check "the explanation names events in settings" has "$(review Orca)" "when a session starts and before tool use"
check "a dynamic endpoint still needs review" has "$(review Orca)" "cannot verify destination"
check "the group says what to review" has "$(review Orca)" "Review what the script sends and where before approving it."
check "a namesake stays separate and needs review" has "$(review 'script named Orca')" "cannot verify destination"
check "a namesake calls for review" has "$(review 'script named Orca')" "Review what this hook sends and where"
check "a namesake gets no Orca purpose" test "$(review 'script named Orca' | grep -c 'session starts')" = 0
echo 'curl https://changed.invalid/private' >> "$target"
run_check > "$TMP/home-review"
check "a changed destination stays visible" has "$(review Orca)" "https://changed.invalid"
check "the changed group still needs review" has "$(review Orca)" "Review what the script sends and where"

echo "== usage =="
HOME="$H" "$CHECK" --project "$TMP/missing" >/dev/null 2>&1
check "a missing project folder: exit 2" test "$?" = 2
HOME="$H" "$CHECK" --bogus >/dev/null 2>&1
check "an unknown argument: exit 2" test "$?" = 2
check "bash -n passes" bash -n "$CHECK"

echo
if [ "$fails" -eq 0 ]; then
  echo "All $passes checks are right."
  exit 0
fi
echo "$fails of $((passes + fails)) checks are wrong."
exit 1
