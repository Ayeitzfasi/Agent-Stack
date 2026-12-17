#!/bin/sh
# Tests /setup-mac's script (2026-12-13-setup-mac.py) on stub commands (KIT-485).
# Every run gets a temporary HOME, ZEROE_AGENTIC_DIR and CLAUDE_CONFIG_DIR, and a PATH that holds
# only the stubs and a few real tools linked by name, so nothing reaches the real HOME or the Mac.
# A stub that stands for a fix (brew install, git clone, git config set, npm, gstack-config set)
# writes a line to a marker file, so a dry run can be shown to run none of them.
HERE=$(cd "$(dirname "$0")" && pwd -P)
SCRIPT="$HERE/2026-12-13-setup-mac.py"
PY=$(command -v python3) || { echo "python3 not found"; exit 1; }
T=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-setup-mac-test.XXXXXX") || exit 1
T=$(cd "$T" && pwd -P)
trap 'rm -rf "$T"' EXIT
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
check() { if eval "$2"; then ok; else bad "$1"; fi; }
perms() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"; }   # GNU stat first, then macOS stat

REAL_STATE="${HOME:-/nonexistent}/.zeroe-agentic/setup-mac"
if [ -e "$REAL_STATE" ]; then real_before=yes; else real_before=no; fi

# Real tools the script and the hook check need, linked by name; nothing else from the system.
TOOLS="$T/tools"
mkdir -p "$TOOLS"
for t in python3 bash mkdir cp chmod cat sh; do
  p=$(command -v "$t") || { echo "$t not found"; exit 1; }
  ln -s "$p" "$TOOLS/$t"
done

MARK="$T/fixes.log"
CALLS="$T/calls.log"
# mk <dir> <name> <body>: a stub shell script
mk() { mkdir -p "$1"; printf '#!/bin/sh\n%s\n' "$3" > "$1/$2"; chmod +x "$1/$2"; }

READY="$T/stubs-ready"
mk "$READY" claude 'case "$1" in
  --version) echo "9.9.9 (Claude Code)";;
  auth) echo "{\"loggedIn\": true, \"authMethod\": \"claude.ai\"}";;
  mcp) echo "claude.ai Atlassian: (remote) - Connected";;
esac'
mk "$READY" gh 'echo "Logged in"'
mk "$READY" orca 'echo orca'
mk "$READY" git 'case "$1" in
  --version) echo "git version 9.9";;
  clone) echo "git $*" >> "$MARK"
    if [ -n "$CLONE_MAKES" ]; then
      for a; do dest=$a; done
      mkdir -p "$dest"; echo 1.107.0.0 > "$dest/VERSION"
      echo "#!/bin/sh" > "$dest/setup"; echo "echo setup >> \"\$MARK\"" >> "$dest/setup"; chmod +x "$dest/setup"
    fi;;
  -C) if [ "$3 $4" = "var GIT_AUTHOR_IDENT" ]; then
      [ "$2" = "$KIT_COPY" ] || exit 1
      echo "Fixture <private-marker@$AUTHOR_DOMAIN> 1234567890 +0000"
    elif [ "$3" = rev-parse ]; then echo "${GSTACK_HEAD:-3acc02fe3f55a3af0ce6a07043e43709f893f4aa}"
    elif [ $# -ge 5 ]; then echo "git $*" >> "$MARK"; else echo "${GIT_HOOKSPATH-hooks}"; fi;;
esac'
mk "$READY" brew 'case "$1" in
  --version) echo "Homebrew 9.9.9";;
  install) echo "brew $*" >> "$MARK"; echo "${BREW_SAYS:-Error: download failed}"; exit 1;;
esac'
mk "$READY" node 'echo "node $*" >> "$CALLS"; echo v22.0.0'
mk "$READY" npm 'echo "npm $*" >> "$MARK"'
mk "$READY" typescript-language-server 'echo 6.1.0'
mk "$READY" fdesetup 'echo "${FV_SAYS:-FileVault is On.}"'
mk "$READY" sysadminctl 'echo "2026-12-13 sysadminctl[1:2] screenLock delay is immediate" >&2'
# launchctl, stubbed: the tests never reach the real launchd. $LAUNCHD holds the one loaded label.
mk "$READY" launchctl 'case "$1" in
  print) [ -f "$LAUNCHD" ] && [ "$(cat "$LAUNCHD")" = "$2" ];;
  bootstrap) echo "launchctl $*" >> "$MARK"; echo "$2/io.zeroe.usage-receiver" > "$LAUNCHD";;
  bootout) echo "launchctl $*" >> "$MARK"; : > "$LAUNCHD";;
  *) exit 1;;
esac'
mk "$READY" defaults 'case "$1" in
  export) cat "$FINDMY";;
  read) echo 0;;
esac'

FINDMY="$T/findmy.plist"
printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' \
  '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
  '<plist version="1.0"><dict><key>Accounts</key><array><dict><key>Services</key><array>' \
  '<dict><key>Name</key><string>CLOUDDESKTOP</string><key>Enabled</key><true/></dict>' \
  '<dict><key>Name</key><string>FIND_MY_MAC</string><key>Enabled</key><true/></dict>' \
  '</array></dict></array></dict></plist>' > "$FINDMY"

# A Mac where everything is in place.
HM="$T/home"
CONF="$HM/.claude"
STATE="$T/state"
mkdir -p "$CONF/plugins" "$CONF/skills/gstack/bin" "$HM/.gstack" "$STATE/secrets" \
  "$STATE/setup-mac/jscpd-check/node_modules/.bin" "$T/work"
chmod 700 "$STATE/secrets"
printf '{"version": 2, "plugins": {"zeroe-agentic@zeroe": [{"version": "abc123"}], "typescript-lsp@claude-plugins-official": [{"version": "1.0.0"}]}}\n' \
  > "$CONF/plugins/installed_plugins.json"
# These fixture entries have no install folders or enabled hooks.
printf '%s\n' '{"enabledPlugins":{"zeroe-agentic@zeroe":false,"typescript-lsp@claude-plugins-official":false}}' > "$CONF/settings.json"
# super-designer as a plugin synced from the Claude account, where such plugins live.
mkdir -p "$CONF/plugins/synced/bucket-1/super-designer/skills/super-designer"
: > "$CONF/plugins/synced/bucket-1/super-designer/skills/super-designer/SKILL.md"
printf '1.107.0.0\n' > "$CONF/skills/gstack/VERSION"
printf 'telemetry: off\nredact_prepush_hook: true\n' > "$HM/.gstack/config.yaml"
mk "$CONF/skills/gstack/bin" gstack-config 'echo "gstack-config $*" >> "$MARK"'
mk "$STATE/setup-mac/jscpd-check/node_modules/.bin" jscpd 'echo "${JS_VERSION:-5.4.3}"'

# sm <PATH> [args]: run the script in the temporary HOME, from a folder that is not a kit repo.
sm() {
  p=$1; shift
  (cd "$T/work" && env -i HOME="$HM" PATH="$p" CLAUDE_CONFIG_DIR="$CONF" ZEROE_AGENTIC_DIR="$STATE" \
    JS_VERSION="$JS_VERSION" KIT_COPY="$KR" AUTHOR_DOMAIN="$AUTHOR_DOMAIN" \
    MARK="$MARK" CALLS="$CALLS" FINDMY="$FINDMY" FV_SAYS="$FV_SAYS" BREW_SAYS="$BREW_SAYS" LAUNCHD="$T/launchd" \
    GSTACK_HEAD="$GSTACK_HEAD" CLONE_MAKES="$CLONE_MAKES" "$PY" -I "$SCRIPT" "$@")
}
# rec <progress file> <step> <field>: one field of a step's record in the progress file
rec() { "$PY" -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["steps"].get(sys.argv[2], {}).get(sys.argv[3], ""))' "$1" "$2" "$3"; }
GSTACK_HEAD=""
CLONE_MAKES=""
status() { "$PY" -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print([s for s in d["steps"] if s["id"]==sys.argv[2]][0][sys.argv[3]])' "$1" "$2" "${3:-status}"; }
FV_SAYS=""
BREW_SAYS=""
P="$READY:$TOOLS"
# The ready Mac has telemetry on too: set it up once, then forget the progress record it made, so
# the cases below start with no progress file.
sm "$P" --apply telemetry > /dev/null || echo "setup: telemetry did not apply on the ready Mac"
rm -f "$STATE/setup-mac/progress.json"
: > "$MARK"

# 1. Steps as data: --list shows every step with its check and fix, and which need sudo.
sm "$P" --list --json > "$T/list.json"; rc=$?
check "list: exit 0" '[ "$rc" = 0 ]'
check "list: homebrew needs sudo" '"$PY" -I -c "import json,sys; d={r[\"id\"]: r for r in json.load(open(sys.argv[1]))}; sys.exit(0 if d[\"homebrew\"][\"sudo\"] and not d[\"node\"][\"sudo\"] else 1)" "$T/list.json"'
check "list: the security checks are person steps" '"$PY" -I -c "import json,sys; d={r[\"id\"]: r for r in json.load(open(sys.argv[1]))}; sys.exit(0 if all(d[i][\"fix\"]==\"person\" for i in (\"filevault\",\"screen-lock\",\"find-my\")) else 1)" "$T/list.json"'
check "list: no step installs Project Ledger" '! grep -qi "project-ledger" "$T/list.json"'

# 2. A dry run before the person confirmed anything: the steps no command can read wait for them.
sm "$P" > "$T/o.md"; rc=$?
check "unconfirmed: exit 1" '[ "$rc" = 1 ]'
check "unconfirmed: Login Items waits for the person" 'grep -q "^| Orca and keep-awake at login | person |" "$T/o.md"'
check "unconfirmed: the stops are grouped" 'grep -q "^Stop 1, at the start.*orca-phone" "$T/o.md" && grep -q "^Stop 2, macOS.*login-items" "$T/o.md"'
check "unconfirmed: a dry run writes no progress file" '[ ! -e "$STATE/setup-mac/progress.json" ]'

# 3. All done: after the person's two confirmations, exit 0 and "nothing to do".
sm "$P" --mark orca-phone > /dev/null && sm "$P" --mark login-items > /dev/null
check "mark: the progress folder is private" '[ "$(perms "$STATE/setup-mac")" = 700 ]'
sm "$P" > "$T/o.md"; rc=$?
check "all done: exit 0" '[ "$rc" = 0 ]'
check "all done: nothing to do" 'grep -q "nothing to do" "$T/o.md"'
check "all done: every row is done" '[ "$(grep -c "^| .* | done |" "$T/o.md")" = "$(grep -c "\"id\"" "$T/list.json")" ]'
check "all done: the three security checks are on" 'grep -q "^| FileVault | done | on |" "$T/o.md" && grep -q "^| Screen lock | done |" "$T/o.md" && grep -q "^| Find My Mac | done | on |" "$T/o.md"'
check "all done: the Zeroe Ledger is found in the kit" 'grep -q "^| Zeroe edition of Ledger | done | shipped in the kit |" "$T/o.md"'
check "all done: outside a kit repo the push guard is skipped" 'grep -q "^| Push guard in the kit repo | done | skipped:" "$T/o.md"'
check "mark: a step with a real check cannot be marked" '! sm "$P" --mark filevault > /dev/null 2>&1'

for version in 'jscpd 5.4.3' '15.4.3' '5.4.30' '5.4.3-beta' '1.5.4.3'; do
  want='to do'
  [ "$version" != 'jscpd 5.4.3' ] || want=done
  JS_VERSION="$version" sm "$P" --starter --recheck --json > "$T/version"
  check "jscpd exact version: $version" '[ "$(status "$T/version" jscpd)" = "$want" ]'
done

for id in hooks filevault screen-lock hookspath codex-signin claude-signin github-signin orca-phone node; do
  sm "$P" --decline "$id" > "$T/no" 2>&1; rc=$?
  check "cannot decline $id" '[ "$rc" = 2 ] && grep -q "optional Mac preferences" "$T/no"'
done
for id in auto-updates login-items find-my; do
  check "record the owner's choice for $id" 'sm "$P" --decline "$id" > /dev/null'
done
FINDMY=/dev/null sm "$P" --starter --recheck --json > "$T/declined"; rc=$?
for id in auto-updates login-items find-my; do
  check "decline persists for $id, separate from done" '[ "$rc" = 0 ] && [ "$(status "$T/declined" "$id")" = declined ] && status "$T/declined" "$id" found | grep -Eq "declined by the owner on [0-9]{4}-[0-9]{2}-[0-9]{2}"'
  sm "$P" --reset "$id" >/dev/null
done
FINDMY=/dev/null sm "$P" --starter --json > "$T/reset"; rc=$?
check "reset restores the Find My prompt" '[ "$rc" = 1 ] && [ "$(status "$T/reset" find-my)" = person ]'
sm "$P" --mark login-items >/dev/null

# 4. FileVault off: a person stop, even though an earlier apply recorded it done.
sm "$P" --apply filevault > /dev/null
FV_SAYS="FileVault is Off."
sm "$P" --json > "$T/o.json"; rc=$?
check "FileVault off: exit 1" '[ "$rc" = 1 ]'
check "FileVault off: a person step" '[ "$(status "$T/o.json" filevault)" = person ]'
check "FileVault off: says how to turn it on" 'status "$T/o.json" filevault you | grep -q "Privacy & Security, FileVault"'
sm "$P" > "$T/o.md"
check "FileVault off: listed in stop 2" 'grep -q "^Stop 2, macOS prompts and settings: filevault" "$T/o.md"'
sm "$P" --apply filevault > "$T/o.txt"; rc=$?
check "FileVault off: --apply never changes it, exit 1" '[ "$rc" = 1 ] && grep -q "yours to do" "$T/o.txt"'
FV_SAYS=""

# 5. The progress file lets a second run skip finished steps.
sm "$P" --apply node > /dev/null
: > "$CALLS"
NONODE="$T/stubs-nonode"
mkdir -p "$NONODE"
for f in "$READY"/*; do [ "$(basename "$f")" = node ] || cp -p "$f" "$NONODE/"; done
P2="$NONODE:$TOOLS"
sm "$P2" --json > "$T/o.json"; rc=$?
check "second run: node is done from the progress file" '[ "$(status "$T/o.json" node)" = done ] && status "$T/o.json" node found | grep -q "progress file"'
check "second run: exit 0" '[ "$rc" = 0 ]'
sm "$P" > /dev/null
check "second run: node is not checked again" '[ ! -s "$CALLS" ]'
sm "$P2" --json --recheck > "$T/o.json"
check "recheck: node is to do again" '[ "$(status "$T/o.json" node)" = "to do" ]'

# 6. --dry-run never calls a fix: with much to do, the marker file stays empty.
EMPTY_HM="$T/home2"
mkdir -p "$EMPTY_HM"
: > "$MARK"
(cd "$T/work" && env -i HOME="$EMPTY_HM" PATH="$P2" CLAUDE_CONFIG_DIR="$EMPTY_HM/.claude" \
  ZEROE_AGENTIC_DIR="$T/state2" MARK="$MARK" CALLS="$CALLS" FINDMY="$FINDMY" \
  "$PY" -I "$SCRIPT" --dry-run --repo "$HERE/../.." > "$T/o.md"); rc=$?
check "dry run: exit 1 with steps to do" '[ "$rc" = 1 ]'
check "dry run: node, gstack and the secrets folder are to do" 'grep -q "^| Node | to do |" "$T/o.md" && grep -q "^| Secrets folder | to do |" "$T/o.md"'
check "dry run: the TypeScript server waits for Node and its plugin is to do" 'grep -q "^| TypeScript language server 6.1.0 | to do | not checked: waits for node |" "$T/o.md" && grep -q "^| TypeScript code-intelligence plugin | to do | file not there |" "$T/o.md"'
check "dry run: gstack's settings wait for gstack" 'grep -q "^| gstack credential check before a push | to do | not checked: waits for gstack |" "$T/o.md"'
check "dry run: no fix command ran" '[ ! -s "$MARK" ]'
check "dry run: super-designer missing is a stop-1 person step" 'grep -q "^| super-designer skill | person | not installed |" "$T/o.md" && grep -q "^Stop 1, at the start.*super-designer" "$T/o.md"'
check "dry run: the missing kit gives the install fix" 'grep -q "^| The kit (zeroe-agentic) | person | not installed | .*plugin install zeroe-agentic@zeroe" "$T/o.md"'
check "dry run: no progress file and no secrets folder made" '[ ! -e "$T/state2" ]'
check "dry run: the temporary HOME stays empty" '[ -z "$(ls -A "$EMPTY_HM")" ]'

# 7. A failed install twice stops with a handoff line; a third try runs nothing.
: > "$MARK"
sm "$P2" --apply node > "$T/o1.txt"; rc1=$?
sm "$P2" --apply node > "$T/o2.txt"; rc2=$?
sm "$P2" --apply node > "$T/o3.txt"; rc3=$?
check "failed install: first try exits 1" '[ "$rc1" = 1 ] && grep -q "failed once" "$T/o1.txt"'
check "failed install: second try stops, exit 3" '[ "$rc2" = 3 ]'
check "failed install: the stop says to write a handoff note" 'grep -q "^STOP (handoff): step node is blocked: it failed twice" "$T/o2.txt" && grep -q "handoff skill" "$T/o2.txt"'
check "failed install: the third try refuses and runs nothing" '[ "$rc3" = 3 ] && [ "$(grep -c "^brew install node" "$MARK")" = 2 ]'
sm "$P2" > "$T/o.md"; rc=$?
check "failed install: the dry run shows it blocked, exit 3" '[ "$rc" = 3 ] && grep -q "^| Node | blocked |" "$T/o.md" && grep -q "^STOP (handoff)" "$T/o.md"'
sm "$P2" --reset node > /dev/null
sm "$P2" --json > "$T/o.json"
check "reset: node is to do again" '[ "$(status "$T/o.json" node)" = "to do" ]'

# 8. IT blocks an install: stop at once and report, no second try.
: > "$MARK"
BREW_SAYS="Error: Operation not permitted"
sm "$P2" --apply node > "$T/o.txt"; rc=$?
BREW_SAYS=""
check "IT block: stops at the first try, exit 3" '[ "$rc" = 3 ] && grep -q "IT may have blocked it" "$T/o.txt"'
check "IT block: tried once" '[ "$(grep -c "^brew install node" "$MARK")" = 1 ]'
sm "$P2" --reset node > /dev/null

# 9. A sudo step is never run: Homebrew missing prints the command for the person.
NOBREW="$T/stubs-nobrew"
mkdir -p "$NOBREW"
for f in "$READY"/*; do [ "$(basename "$f")" = brew ] || cp -p "$f" "$NOBREW/"; done
sm "$NOBREW:$TOOLS" --apply homebrew > "$T/o.txt"; rc=$?
check "sudo step: exit 1, the person runs it" '[ "$rc" = 1 ] && grep -q "your Mac password" "$T/o.txt"'

# 10. The push guard in a copy of the kit repo: to do, then --apply sets it.
KR="$T/kitcopy"
mkdir -p "$KR/.git" "$KR/.claude-plugin"
printf '{"name": "zeroe-agentic"}\n' > "$KR/.claude-plugin/plugin.json"
: > "$MARK"
(cd "$KR" && env -i HOME="$HM" PATH="$P" CLAUDE_CONFIG_DIR="$CONF" ZEROE_AGENTIC_DIR="$STATE" \
  MARK="$MARK" CALLS="$CALLS" FINDMY="$FINDMY" GIT_HOOKSPATH="" "$PY" -I "$SCRIPT" --json) > "$T/o.json"
check "kit copy: the push guard is to do" '[ "$(status "$T/o.json" hookspath)" = "to do" ]'
(cd "$KR" && env -i HOME="$HM" PATH="$P" CLAUDE_CONFIG_DIR="$CONF" ZEROE_AGENTIC_DIR="$STATE" \
  MARK="$MARK" CALLS="$CALLS" FINDMY="$FINDMY" GIT_HOOKSPATH="" "$PY" -I "$SCRIPT" --apply hookspath) > /dev/null
check "kit copy: --apply sets core.hooksPath to hooks" 'grep -q "^git -C $KR config core.hooksPath hooks$" "$MARK"'
sm "$P" --repo "$T/work" > /dev/null 2>&1; rc=$?
check "kit copy: --repo outside a kit copy is refused, exit 2" '[ "$rc" = 2 ]'
: > "$MARK"
for domain in example.invalid users.noreply.github.com.invalid users.noreply.github.com; do
  AUTHOR_DOMAIN="$domain" sm "$P" --repo "$KR" --starter --json > "$T/author" 2>&1; rc=$?
  check "public kit: no author detail, write or blocker" '[ "$rc" = 0 ] && ! grep -q private-marker "$T/author" && [ ! -s "$MARK" ]'
  if [ "$domain" = users.noreply.github.com ]; then
    check "GitHub no-reply needs no warning" '! grep -q "public" "$T/author"'
  else
    check "warn on $domain" 'grep -q "public.*GitHub no-reply" "$T/author"'
  fi
done

hook_target() {
  printf '{"hooks":{"Stop":[{"hooks":[{"type":"http","url":"https://example.invalid/%s"}]}]}}\n' "$1" > "$CONF/settings.json"
}
cp "$CONF/settings.json" "$T/saved-settings"
hook_target first
sm "$P" --mark hooks >/dev/null
sm "$P" --starter --json > "$T/review"
check "approval covers the reviewed hook" '[ "$(status "$T/review" hooks)" = done ]'
hook_target second
sm "$P" --starter --json > "$T/review"
check "even a changed URL path lapses approval" '[ "$(status "$T/review" hooks)" = person ]'
mv "$T/saved-settings" "$CONF/settings.json"

# 12. A failed fix keeps only a short error kind in the progress file, never a path or command
# output (KIT-507); the screen still shows the full text, and a later run resumes from it.
PF="$STATE/setup-mac/progress.json"
: > "$MARK"
BREW_SAYS="Error: cannot write /opt/jdoe/Caches/node.tar"
sm "$P2" --apply node > "$T/o1.txt"; rc1=$?
check "error kind: first failure exits 1" '[ "$rc1" = 1 ]'
check "error kind: the screen shows the full error" 'grep -q "/opt/jdoe/Caches" "$T/o1.txt"'
check "error kind: the record holds the command and exit code only" '[ "$(rec "$PF" node error)" = "\`brew\` exited 1" ] && [ "$(rec "$PF" node attempts)" = 1 ]'
check "error kind: no path, user name or output in the progress file" '! grep -qE "jdoe|/opt/|Error:|node\.tar" "$PF"'
sm "$P" --apply node > "$T/o2.txt"; rc2=$?
check "resume: a later run after one failure records the step done" '[ "$rc2" = 0 ] && [ "$(rec "$PF" node done)" = True ] && [ -z "$(rec "$PF" node attempts)" ]'
sm "$P2" --reset node > /dev/null
sm "$P2" --apply node > /dev/null
sm "$P2" --apply node > "$T/o3.txt"; rc3=$?
BREW_SAYS=""
check "error kind: the second failure stops with a useful reason" '[ "$rc3" = 3 ] && grep -q "^STOP (handoff): step node is blocked: it failed twice (\`brew\` exited 1)" "$T/o3.txt"'
check "error kind: the stop still shows the full error on screen" 'grep -q "/opt/jdoe/Caches" "$T/o3.txt"'
check "error kind: the blocked reason holds no path" '! grep -qE "jdoe|/opt/" "$PF"'
sm "$P2" > "$T/o.md"; rc=$?
check "error kind: the blocked row shows the short kind" '[ "$rc" = 3 ] && grep -q "^| Node | blocked | \`brew\` exited 1 |" "$T/o.md"'
sm "$P2" --reset node > /dev/null

# 13. gstack is pinned to a commit (KIT-506): the right commit is done, a moved tag is refused
# before its setup runs, and a folder at another commit is never read as done.
GSTACK_HEAD=0123456789abcdef0123456789abcdef01234567
sm "$P" --json > "$T/o.json"
check "pin: a checkout at another commit is not done" '[ "$(status "$T/o.json" gstack)" = "to do" ] && status "$T/o.json" gstack found | grep -q "at commit 0123456789ab, not the pinned commit 3acc02f"'
# KIT-526: the pin is compared in full, so a HEAD that shares the first 7 characters is refused.
GSTACK_HEAD=3acc02f000000000000000000000000000000000
sm "$P" --json > "$T/o.json"
check "pin: a HEAD sharing only the first 7 characters is refused" '[ "$(status "$T/o.json" gstack)" = "to do" ] && status "$T/o.json" gstack found | grep -q "at commit 3acc02f00000, not the pinned commit 3acc02f"'
GSTACK_HEAD=3acc02fe3f55a3af0ce6a07043e43709f893f4aa
sm "$P" --json > "$T/o.json"
check "pin: a HEAD at the exact full commit passes the pin" '[ "$(status "$T/o.json" gstack found)" = "1.107.0.0" ]'
GSTACK_HEAD=""
HM3="$T/home3"
mkdir -p "$HM3/.claude"
: > "$MARK"
pin() { (cd "$T/work" && env -i HOME="$HM3" PATH="$P" CLAUDE_CONFIG_DIR="$HM3/.claude" ZEROE_AGENTIC_DIR="$T/state3" \
  MARK="$MARK" CALLS="$CALLS" FINDMY="$FINDMY" GSTACK_HEAD="$GSTACK_HEAD" CLONE_MAKES=1 "$PY" -I "$SCRIPT" "$@"); }
pin --apply gstack > "$T/o.txt"; rc=$?
check "pin: the pinned commit clones, sets up and is done" '[ "$rc" = 0 ] && grep -q "^git clone --branch v1.107.0.0" "$MARK" && grep -q "^setup$" "$MARK"'
HM3="$T/home4"
mkdir -p "$HM3/.claude"
: > "$MARK"
GSTACK_HEAD=0123456789abcdef0123456789abcdef01234567
pin --apply gstack > "$T/o.txt"; rc=$?
check "pin: a tag at another commit is refused, exit 1" '[ "$rc" = 1 ] && grep -q "not the pinned commit 3acc02f: the tag v1.107.0.0 may have moved" "$T/o.txt"'
check "pin: nothing in the wrong clone ran" 'grep -q "^git clone" "$MARK" && ! grep -q "^setup$" "$MARK"'
check "pin: the record names the kind, not the folder" '[ "$(rec "$T/state3/setup-mac/progress.json" gstack error)" = "gstack is not at the pinned commit 3acc02f" ] && ! grep -q "home4" "$T/state3/setup-mac/progress.json"'
pin --json > "$T/o.json"
check "pin: the wrong clone is not read as done" '[ "$(status "$T/o.json" gstack)" = "to do" ]'
GSTACK_HEAD=""

# 14. The telemetry step, on a Mac of its own with two Claude accounts in the profile: the home
# account in ~/.claude and a worker account in its own folder, each with settings already there.
HM5="$T/home5"
ST5="$T/state5"
WK5="$T/worker-home"
mkdir -p "$HM5/.claude" "$WK5" "$ST5"
printf '{"accounts": [{"name": "home", "role": "home"}, {"name": "worker", "role": "worker", "orcaProfileHome": "%s"}]}\n' "$WK5" > "$ST5/profile.json"
printf '{\n  "model": "opus",\n  "env": {"VERCEL_PLUGIN_TELEMETRY": "off"},\n  "hooks": {"Stop": []}\n}\n' > "$HM5/.claude/settings.json"
printf '{"permissions": {"allow": ["Bash(ls:*)"]}}\n' > "$WK5/settings.json"
H_BEFORE=$(cat "$HM5/.claude/settings.json")
W_BEFORE=$(cat "$WK5/settings.json")
tm() { (cd "$T/work" && env -i HOME="$HM5" PATH="$P" CLAUDE_CONFIG_DIR="$HM5/.claude" ZEROE_AGENTIC_DIR="$ST5" \
  MARK="$MARK" CALLS="$CALLS" FINDMY="$FINDMY" LAUNCHD="$T/launchd5" "$PY" -I "$SCRIPT" "$@"); }
KEYF="$ST5/usage/receiver-key"
PLIST="$HM5/Library/LaunchAgents/io.zeroe.usage-receiver.plist"
COPY="$ST5/bin/usage-receiver.py"
# envok <settings file> <key file>: every telemetry variable is there, the header with this key
envok() { "$PY" -I -c 'import json,sys
e = json.load(open(sys.argv[1])).get("env", {})
k = open(sys.argv[2]).read().strip()
want = {"CLAUDE_CODE_ENABLE_TELEMETRY": "1", "OTEL_METRICS_EXPORTER": "otlp", "OTEL_LOGS_EXPORTER": "none",
        "OTEL_EXPORTER_OTLP_METRICS_PROTOCOL": "http/json",
        "OTEL_EXPORTER_OTLP_METRICS_ENDPOINT": "http://127.0.0.1:4318/v1/metrics",
        "OTEL_METRICS_INCLUDE_REPOSITORY": "true", "OTEL_EXPORTER_OTLP_HEADERS": "Authorization=Bearer " + k}
sys.exit(0 if all(e.get(a) == b for a, b in want.items()) else 1)' "$1" "$2"; }
: > "$MARK"
tm --dry-run --json > "$T/t0.json"; rc=$?
check "telemetry dry run: the step is to do" '[ "$(status "$T/t0.json" telemetry)" = "to do" ]'
check "telemetry dry run: each part is reported" 'status "$T/t0.json" telemetry found | grep -q "key: to do.*settings: to do (2 account(s), after the key).*receiver: to do.*launch agent: to do.*loaded: to do"'
check "telemetry dry run: no key, copy or plist made" '[ ! -e "$ST5/usage" ] && [ ! -e "$ST5/bin" ] && [ ! -e "$HM5/Library" ]'
check "telemetry dry run: both settings files unchanged" '[ "$(cat "$HM5/.claude/settings.json")" = "$H_BEFORE" ] && [ "$(cat "$WK5/settings.json")" = "$W_BEFORE" ]'
check "telemetry dry run: launchctl changed nothing, no progress file" '[ ! -s "$MARK" ] && [ ! -e "$ST5/setup-mac" ]'

tm --apply telemetry > "$T/t1.txt"; rc=$?
check "telemetry apply: exit 0, with the restart note" '[ "$rc" = 0 ] && grep -q "^telemetry: done" "$T/t1.txt" && grep -q "Restart running Claude Code sessions" "$T/t1.txt"'
check "telemetry apply: the key file is mode 600 in a 700 folder" '[ "$(perms "$KEYF")" = 600 ] && [ "$(perms "$ST5/usage")" = 700 ]'
check "telemetry apply: the key is at least 32 random bytes (43 characters)" '[ "$(tr -d "\n" < "$KEYF" | wc -c | tr -d " ")" -ge 43 ]'
check "telemetry apply: the home account has every variable and its key" 'envok "$HM5/.claude/settings.json" "$KEYF"'
check "telemetry apply: the worker account has every variable and its key" 'envok "$WK5/settings.json" "$KEYF"'
check "telemetry apply: every key already there is kept" '"$PY" -I -c "import json,sys
h = json.load(open(sys.argv[1])); w = json.load(open(sys.argv[2]))
sys.exit(0 if h[\"model\"] == \"opus\" and h[\"hooks\"] == {\"Stop\": []} and h[\"env\"][\"VERCEL_PLUGIN_TELEMETRY\"] == \"off\" and w[\"permissions\"] == {\"allow\": [\"Bash(ls:*)\"]} else 1)" "$HM5/.claude/settings.json" "$WK5/settings.json"'
check "telemetry apply: a backup of each file as it was" '[ "$(cat "$HM5/.claude/settings.json.before-telemetry")" = "$H_BEFORE" ] && [ "$(cat "$WK5/settings.json.before-telemetry")" = "$W_BEFORE" ]'
check "telemetry apply: the settings, holding the key, are mode 600" '[ "$(perms "$HM5/.claude/settings.json")" = 600 ] && [ "$(perms "$WK5/settings.json")" = 600 ]'
check "telemetry apply: the receiver copy matches the kit's" 'cmp -s "$COPY" "$HERE/../usage-report/2026-12-06-usage-receiver.py"'
check "telemetry apply: the plist runs the copy on port 4318 with the kit folder" '"$PY" -I -c "import plistlib,sys
d = plistlib.load(open(sys.argv[1], \"rb\"))
sys.exit(0 if d[\"Label\"] == \"io.zeroe.usage-receiver\" and d[\"ProgramArguments\"] == [\"/usr/bin/python3\", \"-I\", sys.argv[2], \"--port\", \"4318\"] and d[\"EnvironmentVariables\"] == {\"ZEROE_AGENTIC_DIR\": sys.argv[3]} and d[\"RunAtLoad\"] and d[\"KeepAlive\"] else 1)" "$PLIST" "$COPY" "$ST5"'
check "telemetry apply: loaded with launchctl bootstrap gui/<uid>" '[ "$(grep -c "^launchctl bootstrap gui/[0-9]* $PLIST$" "$MARK")" = 1 ]'

H_AFTER=$(cat "$HM5/.claude/settings.json")
K_AFTER=$(cat "$KEYF")
P_AFTER=$(cat "$PLIST")
: > "$MARK"
tm --apply telemetry > "$T/t2.txt"; rc=$?
check "telemetry again: exit 0, already done" '[ "$rc" = 0 ] && grep -q "^telemetry: already done" "$T/t2.txt"'
check "telemetry again: nothing changed and launchctl was not run" '[ ! -s "$MARK" ] && [ "$(cat "$HM5/.claude/settings.json")" = "$H_AFTER" ] && [ "$(cat "$KEYF")" = "$K_AFTER" ] && [ "$(cat "$PLIST")" = "$P_AFTER" ]'
check "telemetry again: the backup still holds the file as it first was" '[ "$(cat "$HM5/.claude/settings.json.before-telemetry")" = "$H_BEFORE" ]'
tm --json > "$T/t3.json"
check "telemetry again: the dry run says done" '[ "$(status "$T/t3.json" telemetry)" = done ]'

# A kit update brings a new receiver: the copy is to do, and the agent is loaded again.
printf '# an older receiver\n' > "$COPY"
tm --json > "$T/t4.json"
check "new receiver: the step is to do again" '[ "$(status "$T/t4.json" telemetry)" = "to do" ] && status "$T/t4.json" telemetry found | grep -q "receiver: to do"'
tm --apply telemetry > "$T/t5.txt"; rc=$?
check "new receiver: copied, booted out and loaded again" '[ "$rc" = 0 ] && grep -q "^launchctl bootout gui/[0-9]*/io.zeroe.usage-receiver$" "$MARK" && grep -q "^launchctl bootstrap" "$MARK" && cmp -s "$COPY" "$HERE/../usage-report/2026-12-06-usage-receiver.py"'
check "new receiver: the key was reused" '[ "$(cat "$KEYF")" = "$K_AFTER" ]'

# A settings file that does not parse is left alone, and the step stops at once.
printf '{ not json\n' > "$WK5/settings.json"
tm --apply telemetry > "$T/t6.txt"; rc=$?
check "bad settings: stops at once, exit 3" '[ "$rc" = 3 ] && grep -q "^STOP (handoff): step telemetry is blocked: an account.s settings.json does not parse" "$T/t6.txt"'
check "bad settings: the file is left as it was" '[ "$(cat "$WK5/settings.json")" = "{ not json" ]'
check "bad settings: the progress record names no path" '! grep -q "$T" "$ST5/setup-mac/progress.json"'

KEYV=$(tr -d "\n" < "$KEYF")
check "telemetry: the key never appears in the script's output" '! cat "$T"/t[0-9].* | grep -qF -- "$KEYV"'
check "telemetry: the key is not in the progress file" '! grep -qF -- "$KEYV" "$ST5/setup-mac/progress.json"'
check "telemetry: the ready Mac's key never appears in any output" '! cat "$T"/o*.* | grep -qF -- "$(tr -d "\n" < "$STATE/usage/receiver-key")"'

# 11. Nothing reached the real HOME, and a usage error exits 2.
if [ -e "$REAL_STATE" ]; then real_after=yes; else real_after=no; fi
check "real HOME: no progress folder appeared" '[ "$real_before" = "$real_after" ]'
sm "$P" --bogus > /dev/null 2>&1; rc=$?
check "an unknown option exits 2" '[ "$rc" = 2 ]'
sm "$P" --apply no-such-step > /dev/null 2>&1; rc=$?
check "an unknown step exits 2" '[ "$rc" = 2 ]'

# Codex plugin operations use an account-shaped scratch home and a simulated runtime. No live
# account or managed policy file is used. Each failed operation modifies files before it fails.
codex_fixture() {
  HOME="$HM" "$PY" -I - "$SCRIPT" "$T" "$1" <<'PY'
import fcntl
import json
import os
from pathlib import Path
import runpy
import sys

import shutil
import subprocess
fixture = runpy.run_path(str(Path(sys.argv[1]).with_name("2026-12-17-package-fixture.py")))
setup = runpy.run_path(sys.argv[1])
case = sys.argv[3]
scratch_root = Path(sys.argv[2]) / case
scratch_root.mkdir()
os.environ["HOME"] = str(scratch_root)
install = setup["install_codex_kit"]
scope = install.__globals__
usage = runpy.run_path(str(setup["USAGE_PY"]))
home = Path.home() / usage["ORCA_CODEX_ACCOUNTS"] / case / "home"
home.mkdir(parents=True)
os.environ.pop("CODEX_THREAD_ID", None)
os.environ["CODEX_HOME"] = str(home)
shared = Path.home() / ".codex/plugins"
shared.mkdir(parents=True)
if case != "standalone":
    (home / "plugins").symlink_to(scratch_root if case == "wrong-link" else shared)
if case == "nested-link":
    (shared / "cache").symlink_to(scratch_root)
if case == "catalog-link":
    (home / ".tmp").symlink_to(scratch_root)
claude = scratch_root / "claude"
market = claude / "plugins/known_marketplaces.json"
market.parent.mkdir(parents=True)
market.write_text(json.dumps({"zeroe": {"source": {"source": "github", "repo": "example/kit", "ref": "main"}}}))
ctx = {"claude_dir": str(claude)}
if case == "standalone":
    source = setup["codex_install_source"]
    assert source(ctx) == ("example/kit", "main")
    saved = market.read_text()
    market.write_text(saved.replace('"main"', '"prod"'))
    assert source(ctx) == ("example/kit", "prod")
    assert source(ctx, "example/other") == ("example/other", "main")
    market.write_text(saved)
catalog, cache = (home / path for path in setup["CODEX_STORE_PATHS"])
config = home / "config.toml"
local = case == "local-source"
root = scratch_root / "source" if local else catalog
repo = "another/kit" if case == "other-git" else "example/kit"
source = str(root) if local else "https://github.com/%s.git" % repo
kind = "local" if local else "git"
marketplace = {"sourceType":kind, "source":source}
initial = 'model = "chosen"\n'
enabled = (initial + '[marketplaces.zeroe]\nsource_type = "' + kind + '"\nsource = ' + json.dumps(source)
           + '\nref = "main"\n[plugins."zeroe-agentic@zeroe"]\nenabled = true\n')
config.write_text(enabled if local or case == "other-git" else initial)
git_env = dict(PATH=os.environ["PATH"], HOME=str(scratch_root), GIT_CONFIG_NOSYSTEM="1",
               GIT_AUTHOR_NAME="Fixture", GIT_AUTHOR_EMAIL="test@example.invalid",
               GIT_COMMITTER_NAME="Fixture", GIT_COMMITTER_EMAIL="test@example.invalid")

def git(*args, cwd=None):
    if args[0] == "ls-remote":
        assert args[2] == source and args[3] == "refs/heads/main"
        return git("rev-parse", "HEAD", cwd=root) + " " + args[3]
    return subprocess.check_output(["git", *args], env=git_env, cwd=cwd, text=True).strip()

def stage():
    fixture["populate"](root)
    (root / "revision").write_text(str(refresh))
    if not local:
        (root / ".codex-marketplace-install.json").unlink(missing_ok=True)
        git("init", "-q", cwd=root)
        git("add", ".", cwd=root)
        git("commit", "--allow-empty", "-qm", "fixture", cwd=root)
        if case == "codex-only":
            fixture["receipt"](root, source, git("rev-parse", "HEAD", cwd=root))

untouched = home / "unrelated"
untouched.write_text("keep")
guard = scratch_root / "managed-guard"
guard.write_text("guard remains in effect")
calls = []
refresh = 1
fail = None
fallbacks = ["OTHER.md"]

def rpc(binary, cwd, target, call):
    assert target == str(home)
    if call["method"] in ("hooks/list", "skills/list"):
        key = call["method"].split("/")[0]
        host = dict(source="user", eventName="stop", enabled=True, command="true")
        if case == "fresh-hooks" and cache.exists():
            host["pluginId"] = setup["CODEX_PLUGIN"]
        items = [host] if key == "hooks" else [
            dict(pluginId=setup["CODEX_PLUGIN"], name=name, path=str(path), enabled=True)
            for name, path in setup["skill_files"](cache / "local").items()]
        return [dict(data=[dict(cwd=cwd, errors=[], warnings=[], **{key:items})])]
    if call["method"] == "config/read":
        return [{"config": {setup["CODEX_FALLBACK_KEY"]: fallbacks}}]
    assert call["method"] == "config/value/write"
    assert call["params"]["value"] == ["OTHER.md", "CLAUDE.md"]
    if fail == "config":
        return [{"status": "okOverridden"}]
    fallbacks.append("CLAUDE.md")
    return [{"status": "ok"}]

def command(binary, target, cwd, *args):
    global refresh
    assert binary == (str(fallback) if case.startswith("path-") else "/scratch-runtime/codex")
    assert target == home and guard.read_text() == "guard remains in effect"
    assert config.read_text().startswith('model = "chosen"\n')
    calls.append(args[:2])
    if args == ("marketplace", "list"):
        if case == "local-source":
            stage()
            return {"marketplaces": [{"name": "zeroe", "root": str(scratch_root / "source"),
                     "marketplaceSource": {"sourceType": "local", "source": str(scratch_root / "source")}}]}
        repo = "another/kit" if case == "other-git" else "example/kit"
        return {"marketplaces": [{"name": "zeroe", "root": str(catalog),
                 "marketplaceSource": {"sourceType": "git", "source": "https://github.com/%s.git" % repo}}]
                if catalog.exists() else []}
    if args[:2] == ("marketplace", "add"):
        assert args[2:] == ("example/kit", "--ref", "main")
        already = catalog.exists()
        config.write_text(enabled)
        catalog.mkdir(parents=True, exist_ok=True)
        stage()
        return {"marketplaceName": "zeroe", "installedRoot": str(catalog), "alreadyAdded": already}
    if args[:2] == ("marketplace", "upgrade"):
        assert args[2:] == ("zeroe",)
        stage()
        return {"selectedMarketplaces": ["zeroe"], "errors": ["unavailable"] if fail == "upgrade" else []}
    if args == ("add", "zeroe-agentic@zeroe"):
        assert not cache.exists()
        shutil.copytree(root, cache / "local")
        if case == "codex-only":
            record = cache / "local/.codex-marketplace-install.json"
            assert record.read_bytes() == (root / record.name).read_bytes()
            if refresh == 2:
                record.unlink()  # A catalog-only receipt must not change the package digest.
        if case == "installed" and refresh == 1:
            fixture["receipt"](cache / "local", source, git("rev-parse", "HEAD", cwd=root))
        if case == "fresh-content":
            (cache / "local/revision").write_text("changed")
        config.write_text(enabled)
        if fail == "plugin":
            config.write_text("partial")
            raise setup["Refused"]("planted plugin error")
        return {}
    assert args == ("list", "--marketplace", "zeroe")
    return {"installed": [dict(pluginId=setup["CODEX_PLUGIN"], enabled=True, installed=True, version="local",
                               source=dict(source="local", path=str(root)), marketplaceSource=marketplace)]}

from unittest.mock import patch
probes_seen = 0
def processes(argv, **opts):
    global probes_seen
    probes_seen += 1
    assert argv[0] == "ps" and "comm=" in argv[-1] and "args" not in argv[-1]
    if case == "busy" or (case == "late" and probes_seen > 1):
        return 0, "/private fixture/bin/codex\n"
    if case == "unavailable":
        return 1, "private fixture"
    return 0, "46 unrelated"

usage.update(codex_paths=lambda **opts: {"binary": "/scratch-runtime/codex"},
             codex_app_server=rpc)
with patch.object(runpy, "run_path", return_value=usage):
    with patch.dict(scope, codex_plugin_command=command, run=processes, git=git):
        def refused(path):
            try:
                install(path, ctx)
            except setup["Refused"]:
                return
            raise AssertionError("install accepted a refused fixture")

        if case in ("busy", "inside", "unavailable", "late"):
            if case == "inside":
                os.environ["CODEX_THREAD_ID"] = "fixture"
            (cache / "local").mkdir(parents=True)
            (cache / "local/revision").write_text("original")
            refused(str(home))
            assert not calls and not catalog.exists() and (cache / "local/revision").read_text() == "original"
        elif case.startswith("path-"):
            usage["codex_paths"] = lambda **opts: {"binary": None}
            fallback = scratch_root / "App Resources/bin/codex"
            fallback.parent.mkdir(parents=True)
            os.environ["PATH"] = str(fallback.parent)
            probes = []
            def help_only(argv, **opts):
                if argv[0] == "ps":
                    return processes(argv, **opts)
                assert argv[:2] == [str(fallback), "plugin"] and argv[-1] == "--help"
                assert opts["env"]["CODEX_HOME"] == str(home)
                probes.append(" ".join(argv[2:-1]))
                flags = "--json --ref --marketplace"
                if case == "path-generic":
                    return 0, "Usage: codex plugin [OPTIONS]\n" + flags
                if case == "path-old" and probes[-1] == "marketplace upgrade":
                    return 2, ""
                if case == "path-flags" and probes[-1] == "list":
                    flags = "--json --marketplace-name"
                return 0, "Usage: " + " ".join(argv[:-1]) + " [OPTIONS]\n" + flags
            if case != "path-missing":
                fallback.touch(mode=0o700)
            with patch.dict(scope, run=help_only):
                if case == "path-ok":
                    assert install(str(home), ctx) == 0
                    assert set(probes) == {"marketplace list", "marketplace add", "marketplace upgrade", "add", "list"}
                    assert (cache / "local/revision").read_text() == "1"
                    fail = "plugin"
                    refresh = 2
                    refused(str(home))
                    assert (cache / "local/revision").read_text() == (catalog / "revision").read_text() == "1"
                else:
                    try:
                        install(str(home), ctx)
                    except setup["Refused"] as e:
                        assert "Settings" in str(e) and "Agents" in str(e)
                    else:
                        raise AssertionError("unsupported runtime")
                    assert not calls and not catalog.exists() and not cache.exists()
        elif case == "codex-only":
            os.environ["CLAUDE_CONFIG_DIR"] = str(scratch_root / "no-claude")
            args = ["--codex-kit", str(home), "--codex-source", "example/kit"]
            for invalid in (args[:-1] + ["../kit"], args + ["--dry-run"], args[2:], args + args[2:]):
                assert setup["main"](invalid) == 2
            assert not calls
            assert setup["main"](args) == 0
            refresh = 2
            assert setup["main"](args) == 0
            assert calls.count(("marketplace", "upgrade")) == 1
            assert (cache / "local/revision").read_text() == "2"
        elif case in ("local-source", "other-git"):
            from contextlib import redirect_stdout
            from io import StringIO
            if case == "other-git":
                catalog.mkdir(parents=True)
            else:
                (scratch_root / "source").mkdir()
            output = StringIO()
            with redirect_stdout(output):
                assert install(str(home), {}, "example/kit") == 0
                refresh = 2
                assert install(str(home), {}) == 0
            assert ("local folder" if case == "local-source" else "different Git source") in output.getvalue()
            assert ("marketplace", "add") not in calls
            assert calls.count(("marketplace", "upgrade")) == (0 if case == "local-source" else 2)
            assert (shared / "cache/zeroe/zeroe-agentic/local/revision").read_text() == "2"
            assert 'Hooks need review' in output.getvalue().splitlines()[0]
            assert 'Only the owner decides' in output.getvalue().splitlines()[0]
            assert 'fresh Orca Codex terminal' in output.getvalue().splitlines()[0]
            assert 'Existing chats may retain warnings' in output.getvalue().splitlines()[0]
        elif case in ("wrong-link", "nested-link", "catalog-link"):
            refused(str(home))
            assert not calls
        elif case in ("different", "missing", "locked", "shared-locked"):
            if case == "missing":
                os.environ.pop("CODEX_HOME")
            lock = os.open(shared if case == "shared-locked" else home, os.O_RDONLY)
            try:
                if case in ("locked", "shared-locked"):
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                path = home if case in ("locked", "shared-locked") else home.parent.parent / "other/home"
                if case == "different":
                    path.mkdir(parents=True)
                refused(str(path))
            finally:
                os.close(lock)
            assert not calls and not catalog.exists() and not cache.exists()
        elif case in ("partial", "fresh-hooks", "fresh-content"):
            if case == "partial":
                fail = "config"
            refused(str(home))
            assert not catalog.exists() and not cache.exists()
        else:
            assert install(str(home), ctx) == 0
            assert install(str(home), ctx) == 0
            assert calls.count(("marketplace", "upgrade")) == 1
            assert fallbacks == ["OTHER.md", "CLAUDE.md"]
            refresh = 2
            if case in ("upgrade", "plugin"):
                fail = case
                refused(str(home))
                refresh = 1
            else:
                assert install(str(home), ctx) == 0
            assert (catalog / "revision").read_text() == (cache / "local/revision").read_text() == str(refresh)
            if case != "standalone":
                assert (shared / "cache/zeroe/zeroe-agentic/local/revision").read_text() == str(refresh)

if case != "standalone":
    assert (home / "plugins").is_symlink()
assert not list(shared.glob(".zeroe-kit-*"))
assert config.read_text() == (enabled if (cache / "local/.codex-plugin").exists() else initial)
assert untouched.read_text() == "keep" and guard.read_text() == "guard remains in effect"
assert not list(home.glob(".zeroe-kit-*"))
PY
}
for case in busy inside unavailable late installed codex-only missing different locked partial fresh-hooks fresh-content upgrade plugin standalone shared-locked wrong-link nested-link catalog-link local-source other-git path-ok path-old path-flags path-generic path-missing; do
  if codex_fixture "$case" > "$T/codex-$case.log" 2>&1; then
    ok
  else
    cat "$T/codex-$case.log"
    bad "Codex kit fixture $case"
  fi
done

if "$PY" -I - "$HERE" <<'PY'
from pathlib import Path
import sys
skill = Path(sys.argv[1])
root = skill.parents[1]
def message(path):
    return next(line for line in path.read_text().splitlines() if line.startswith("> Set up this Mac"))
start = message(root / "README.md")
assert start == message(root / "docs/guide/2026-12-16-second-mac-checklist.md")
assert all(text in start for text in ("<project-owner>/<project>", "<owner>/<repo>", "skills/setup-mac/SKILL.md", "Ask before each change"))
text = (skill / "SKILL.md").read_text()
assert all(word in text for word in ("claude plugin install", "--codex-kit", "all Codex sessions", "--starter --recheck"))
PY
then ok; else bad "the download and both guides start from the same message"; fi
check "only requested bot in private Home" 'grep -q "/project-bot create" "$HERE/SKILL.md" && grep -q "no owner request" "$HERE/SKILL.md"'
check "legacy handover keeps one manager" 'grep -q "owner pause the old schedule" "$HERE/SKILL.md" && grep -q "incumbent hand over the existing run" "$HERE/SKILL.md"'

echo "setup-mac: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
