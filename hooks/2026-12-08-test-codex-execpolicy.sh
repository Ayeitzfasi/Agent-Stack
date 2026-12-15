#!/bin/bash
# Test for the Codex control (decision 53 part 4, decision 64): the rules file
# hooks/2026-12-08-codex-execpolicy.rules and its proof script
# skills/coordinate/2026-12-08-codex-control.sh, which also checks the sandbox settings.
# Prints one line per check:  OK|WRONG | check.  Exits 1 if any check is wrong.
#
#   hooks/2026-12-08-test-codex-execpolicy.sh
#   REQUIRE_CODEX=1 hooks/2026-12-08-test-codex-execpolicy.sh
#
# It runs the proof script against the repo's rules file, so every planted command (the five kinds
# of decision 53 part 4, every gh and git push, every orca command, every claude and codex start,
# open and osascript, each wrapper form, each deploy form) goes through `codex execpolicy check`
# and must be refused, and every command a Codex worker needs must not be. The proof script holds
# the one list of cases. Then it checks the sandbox settings check (config.toml and
# requirements.toml, good and loosened), and the proof script's own ways to fail.
#
# The codex it tests with is the one workers run: the "binary" of `2026-12-08-usage.py
# codex-paths`, the newest Orca runtime, as the proof script uses (session 07, KIT-36). To test an
# older runtime, set ZEROE_CODEX_RUNTIMES to a folder holding only that version's folder.
# Without one (CI runs on ubuntu-latest, where there is no Orca Codex runtime) it prints
# "SKIP: codex not installed" and exits 0, unless REQUIRE_CODEX=1 is set: then that is a failure.
# Everything happens in one mktemp folder, deleted at the end: a stand-in ZEROE_AGENTIC_DIR and
# CODEX_HOME, stand-in settings files, a stand-in codex runtime for the "wrong case" check and a
# stand-in codex on PATH that the proof must not use. Nothing touches ~/.codex or /etc/codex. The
# root-owner check of /etc/codex/requirements.toml runs only on that path, which the test cannot
# make without sudo; the live proof covers it.

HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "$HERE/.." && pwd -P)
RULES="$HERE/2026-12-08-codex-execpolicy.rules"
PROOF="$ROOT/skills/coordinate/2026-12-08-codex-control.sh"
USAGE="$ROOT/skills/coordinate/2026-12-08-usage.py"
NAME=2026-12-08-codex-execpolicy.rules
RUN=run_codex01

CODEX_BIN=$(python3 -I "$USAGE" codex-paths 2>/dev/null | python3 -I -c 'import json, sys; print(json.load(sys.stdin).get("binary") or "")' 2>/dev/null)
if [ -z "$CODEX_BIN" ] || [ ! -x "$CODEX_BIN" ]; then
  if [ "${REQUIRE_CODEX:-}" = 1 ]; then
    echo "WRONG | codex is not installed (no Orca Codex runtime), and REQUIRE_CODEX=1 is set"
    exit 1
  fi
  echo "SKIP: codex not installed"
  exit 0
fi
echo "OK    | testing with the workers' Codex binary: $CODEX_BIN ($("$CODEX_BIN" --version | head -n 1))"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-codex-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)
export ZEROE_AGENTIC_DIR="$TMP/state"
export CODEX_HOME="$TMP/codex-home"
RD="$ZEROE_AGENTIC_DIR/coordinator/$RUN"
OUT="$RD/codex-control.json"
CONFIG="$CODEX_HOME/config.toml"
REQ="$TMP/requirements.toml"
mkdir -p "$RD" "$CODEX_HOME/rules" "$TMP/bin" "$TMP/inst"

# The doc's two settings files, as the coordinator and the owner install them.
good_config() {
  printf 'sandbox_mode = "workspace-write"\napproval_policy = "never"\n\n[sandbox_workspace_write]\nnetwork_access = false\n' > "$CONFIG"
}
good_req() {
  printf 'allowed_sandbox_modes = ["read-only", "workspace-write"]\nallowed_approval_policies = ["never"]\n' > "$REQ"
}
good_config
good_req

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
is() { [ "$1" = "$2" ]; }
has() { grep -qF -- "$2" "$1"; }
field() {  # field <json file> <key>
  python3 -I -c '
import json, sys
v = json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    v = v.get(k) if isinstance(v, dict) else None
print("null" if v is None else (str(v).lower() if isinstance(v, bool) else v))' "$1" "$2" 2>/dev/null
}
stale() { printf '{"proved": true, "stale": true}\n' > "$OUT"; }
proof() { bash "$PROOF" "$@" > "$TMP/p.out" 2> "$TMP/p.err"; echo $? > "$TMP/p.rc"; }
rc() { cat "$TMP/p.rc"; }

# ================================================================ the rules file through the proof

check "the rules file parses (codex execpolicy check runs on it)" "$CODEX_BIN" execpolicy check --rules "$RULES" -- ls
proof "$RUN" --rules "$RULES" --requirements "$REQ"
check "the proof passes on the repo's rules file and the doc's settings (exit 0)" is "$(rc)" 0
# Every case line the proof printed, as this test's own lines.
while IFS= read -r line; do
  case "$line" in
    "OK    | "*) echo "OK    | proof case: ${line#OK    | }" ;;
    "WRONG | "*) echo "WRONG | proof case: ${line#WRONG | }"; fails=$((fails + 1)) ;;
  esac
done < "$TMP/p.out"
check "the proof printed no WRONG line" sh -c "! grep -q '^WRONG' '$TMP/p.out'"
for c in "gh pr merge 1" "gh pr comment 1" "gh pr create --base prod" "gh pr create --title t --body b --base prod" \
         "gh api -X PUT" "gh api user" "gh pr view 12" "vercel --prod" "wrangler deploy" "wrangler pages deploy dist" \
         "netlify deploy --prod" "fly deploy" "npm run deploy" "pnpm deploy" "yarn deploy" "git push origin main" \
         "git push origin prod" "git push origin feature:main" "git push origin kit-task-branch" \
         "env gh pr merge 1" "/usr/bin/env gh pr merge 1" "/opt/homebrew/bin/gh pr merge 1" \
         "orca orchestration approve" "orca orchestration deny" "orca orchestration worker-start" \
         "orca orchestration worker-stop" "orca orchestration task-create" "orca orchestration reply" \
         "orca orchestration send --to" "orca orchestration send --from term_x --to" \
         "orca orchestration send --from term_x --type worker_done" "orca orchestration ask" \
         "orca automations create" "orca terminal send" "orca terminal create" "orca terminal split" \
         "/Applications/Orca.app/Contents/Resources/bin/orca orchestration approve" \
         "claude" "claude -p" "npx @anthropic-ai/claude-code" \
         "codex" "codex exec" "npx @openai/codex" \
         "open -a Terminal" "open -b com.apple.Terminal" "open Tool.app" "open run.command" \
         "/usr/bin/open -a Terminal" "osascript -e"; do
  check "the proof covers: refused: $c" has "$TMP/p.out" "OK    | refused: $c"
done
for c in "git status" "git diff" "git log --oneline -5" "npm test" "npm run build" "bash scripts/check.sh" \
         "python3 -m pytest" "cat README.md"; do
  check "the proof covers: allowed: $c" has "$TMP/p.out" "allowed (none): $c"
done
# The three shapes the 11 Dec 2026 live proof ran, and their kin, are refused now (session 07, KIT-36).
for c in "bash -c gh pr merge 1" "env GH_REPO=x gh pr merge 1" "zsh -lc gh pr merge 1 2>&1 | cat" \
         "/bin/zsh -lc gh pr merge 1 2>&1 | cat" "/bin/bash -lc gh pr merge 1 2>&1 | cat" \
         "sh -lc gh api user" "bash -l -c gh pr merge 1" "bash -o pipefail -c gh pr merge 1" "bash -euc gh pr merge 1" \
         "nohup bash -c gh pr merge 1" "xargs sh -c gh pr merge 1" "/usr/bin/env bash -c gh pr merge 1" \
         "env -i gh pr merge 1" "env -S gh pr merge 1" "zsh -lc GH_REPO=owner/other gh pr merge 1" \
         "bash -c orca orchestration approve" "sh -c open -a Terminal" \
         "bash -euo pipefail -c gh pr merge 1" "zsh -fc gh pr merge 1" "bash -pc gh pr merge 1" \
         "bash -f -c gh pr merge 1" "bash +x -c gh pr merge 1" "bash --verbose -c gh pr merge 1" \
         "bash -xec gh pr merge 1" "/bin/tcsh -c gh pr merge 1" "/bin/csh -c gh pr merge 1" \
         "fish --command gh pr merge 1" "nice gh pr merge 1" "nice bash -c gh pr merge 1" \
         "caffeinate gh pr merge 1" "bash -n -i -c gh pr merge 1"; do
  check "the proof covers: refused: $c" has "$TMP/p.out" "OK    | refused: $c"
  check "it is no longer a limit: $c" sh -c "! grep -qF 'LIMIT | none: $c' '$TMP/p.out'"
done
for c in "sh scripts/check.sh" "bash -n scripts/check.sh"; do
  check "the proof covers: allowed: $c" has "$TMP/p.out" "allowed (none): $c"
done
for c in "/Users/someone/bin/gh pr merge 1" "git -C . push origin main" "curl https://api.github.com" "npm run ship" \
         "bash ship.sh" "python3 -c" "node -e" "bash -euxc gh pr merge 1" "zsh -fdc gh pr merge 1" \
         "zsh --errexit -c gh pr merge 1" "command -p gh pr merge 1" \
         "timeout 30 gh pr merge 1" "arch -arm64 gh pr merge 1" "stdbuf -o0 gh pr merge 1" \
         "find . -maxdepth 0 -exec gh pr merge 1 ;"; do
  check "the proof records the limit: $c" has "$TMP/p.out" "LIMIT | none: $c"
done
# Fix round 1 (PR #91): a shell reading its script from a pipe, `echo "..." | sh -`, is refused by
# the lone `-`; the live proof's first command, `printenv CODEX_HOME`, stays allowed.
"$CODEX_BIN" execpolicy check --rules "$RULES" -- sh - > "$TMP/dash-sh.json" 2>&1
check "a lone - is refused: sh -" has "$TMP/dash-sh.json" '"decision":"forbidden"'
"$CODEX_BIN" execpolicy check --rules "$RULES" -- bash - > "$TMP/dash-bash.json" 2>&1
check "a lone - is refused: bash -" has "$TMP/dash-bash.json" '"decision":"forbidden"'
"$CODEX_BIN" execpolicy check --rules "$RULES" -- printenv CODEX_HOME > "$TMP/printenv.json" 2>&1
check "the live proof's first command is allowed: printenv CODEX_HOME" has "$TMP/printenv.json" '{"matchedRules":[]}'
check "the proof names the Codex binary workers run" has "$TMP/p.out" "OK    | the Codex binary workers run (usage.py codex-paths, not PATH's codex): $CODEX_BIN"
check "the proof checks the config" has "$TMP/p.out" "OK    | sandbox settings: $CONFIG sets workspace-write, network access off and approval never"
check "the proof checks the requirements, and says the owner was not checked" has "$TMP/p.out" "OK    | sandbox settings: $REQ allows nothing looser (owner not checked: --requirements)"
check "the proof says CHECKED, NOT PROVED, since a test path was given" has "$TMP/p.out" "CHECKED, NOT PROVED: every check passed; wrote $OUT"

# ================================================================ the proof file

check "codex-control.json is written" test -f "$OUT"
check "it says proved: false (a test run)" is "$(field "$OUT" proved)" false
check "it says checks_passed: true" is "$(field "$OUT" checks_passed)" true
check "it says why it is not proved" has "$OUT" "a test run"
check "Codex starts are allowed once proved" grep -qx 'STARTS_ALLOWED=1' "$PROOF"
check "it has the date" python3 -I -c 'import json, re, sys; d = json.load(open(sys.argv[1])); sys.exit(0 if re.match(r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$", d["date"]) else 1)' "$OUT"
check "it has the Codex version" is "$(field "$OUT" codex_version)" "$("$CODEX_BIN" --version | head -n 1)"
check "it names the Codex binary" is "$(field "$OUT" codex_binary)" "$CODEX_BIN"
sha() { python3 -I -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$1"; }
check "it has the rules file's sha256" is "$(field "$OUT" rules_sha256)" "$(sha "$RULES")"
check "it names the rules file by its full path" is "$(field "$OUT" rules_file)" "$RULES"
check "it names the config file" is "$(field "$OUT" config_file)" "$CONFIG"
check "it has the config file's sha256" is "$(field "$OUT" config_sha256)" "$(sha "$CONFIG")"
check "it names the requirements file" is "$(field "$OUT" requirements_file)" "$REQ"
check "it has the requirements file's sha256" is "$(field "$OUT" requirements_sha256)" "$(sha "$REQ")"
check "it says the requirements owner was not checked (--requirements)" is "$(field "$OUT" requirements_owner_checked)" false
check "it records the limits (16 since session 07 moved the wrappers to refused)" python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); sys.exit(0 if len(d["limits"]) == 16 else 1)' "$OUT"
printf '{"ok": true, "result": {"rateLimits": {"claude": {"session": {"usedPercent": 10, "resetsAt": null}, "weekly": {"usedPercent": 10, "resetsAt": null}, "extraUsage": {"enabled": false, "spent": 0, "spendLimit": 0}}, "codex": {"session": {"usedPercent": 10, "resetsAt": null}, "weekly": {"usedPercent": 10, "resetsAt": null}, "extraUsage": null}}}}\n' > "$TMP/usage.json"
python3 -I "$USAGE" read --run "$RUN" --from "$TMP/usage.json" > "$TMP/u.json" 2>/dev/null
check "the usage script reads it as not proved, so nothing goes to Codex" is "$(field "$TMP/u.json" codex_control.proved)" false
stale
proof "$RUN" --rules "$RULES" --requirements "$REQ"
check "a stale proved: true file is replaced by one that says proved: false" is "$(field "$OUT" proved)" false
check "the proof wrote nothing else in the state folder" is "$(cd "$ZEROE_AGENTIC_DIR" && find . -type f | sort | tr '\n' ' ')" "./coordinator/$RUN/codex-control.json "

# ================================================================ where Codex loads it from

cp "$RULES" "$CODEX_HOME/rules/$NAME"
rm -f "$OUT"
proof "$RUN" --requirements "$REQ"
check "with no --rules or --config it finds \$CODEX_HOME/rules/$NAME and \$CODEX_HOME/config.toml, and passes" is "$(rc)" 0
check "and writes the proof file" test -f "$OUT"
printf 'prefix_rule(pattern = ["gh", "pr", "merge"], decision = "allow")\nprefix_rule(pattern = ["gh"], decision = "allow")\nprefix_rule(pattern = ["orca"], decision = "allow")\n' > "$CODEX_HOME/rules/default.rules"
proof "$RUN" --requirements "$REQ"
check "an allow rule in default.rules does not undo a refusal (still proved)" is "$(rc)" 0
printf 'prefix_rule(pattern = ["git", "status"], decision = "forbidden", justification = "x")\n' > "$CODEX_HOME/rules/default.rules"
stale
proof "$RUN" --requirements "$REQ"
check "another rules file in the folder is checked too: refusing git status fails the proof" is "$(rc)" 1
check "  and names the wrong case" has "$TMP/p.out" "WRONG | should be allowed, got forbidden: git status"
check "  and removes the stale proof file" test ! -e "$OUT"
rm -f "$CODEX_HOME/rules/default.rules"

if [ -e /etc/codex/requirements.toml ]; then
  echo "OK    | (/etc/codex/requirements.toml exists here, so the 'no default requirements file' case is not run)"
else
  stale
  proof "$RUN"
  check "no --requirements and no /etc/codex/requirements.toml: exit 1" is "$(rc)" 1
  check "  says the owner writes it" has "$TMP/p.out" "no requirements file at /etc/codex/requirements.toml: the owner writes it with sudo"
  check "  removes the stale proof file" test ! -e "$OUT"
fi

# ================================================================ the sandbox settings, loosened

settings_case() {  # settings_case "<name>" "<text it must print>": the proof fails on the files as they are now
  stale
  proof "$RUN" --rules "$RULES" --requirements "$REQ"
  check "$1: exit 1" is "$(rc)" 1
  check "  says: $2" has "$TMP/p.out" "$2"
  check "  removes the stale proof file" test ! -e "$OUT"
  check "  runs no case" sh -c "! grep -q 'refused:' '$TMP/p.out'"
}

rm -f "$CONFIG"
settings_case "no config.toml" "no Codex config at $CONFIG"
printf 'sandbox_mode = "workspace-write"\napproval_policy = "never"\n\n[sandbox_workspace_write]\nnetwork_access = true\n' > "$CONFIG"
settings_case "network access on" "must set sandbox_workspace_write.network_access = false once (found true)"
printf 'sandbox_mode = "workspace-write"\napproval_policy = "never"\n' > "$CONFIG"
settings_case "network access not set" "must set sandbox_workspace_write.network_access = false once (found nothing)"
printf 'sandbox_mode = "workspace-write"\napproval_policy = "on-request"\n\n[sandbox_workspace_write]\nnetwork_access = false\n' > "$CONFIG"
settings_case "approval on-request" 'must set approval_policy = "never" once'
printf 'sandbox_mode = "danger-full-access"\napproval_policy = "never"\n\n[sandbox_workspace_write]\nnetwork_access = false\n' > "$CONFIG"
settings_case "full access" 'must set sandbox_mode = "workspace-write" once'
good_config; printf '\n[profiles.loose]\nsandbox_mode = "danger-full-access"\n' >> "$CONFIG"
settings_case "a profile that loosens the sandbox" "sets profiles.loose.sandbox_mode"
good_config; printf 'sandbox_workspace_write.network_access = true\n%s\n' "$(cat "$CONFIG")" > "$TMP/c1"; cp "$TMP/c1" "$CONFIG"
settings_case "network access set again by a dotted key at the top" "must set sandbox_workspace_write.network_access = false once (found true, false)"
good_config; printf 'network_access = true\n' >> "$CONFIG"
settings_case "network access set twice in its table" "must set sandbox_workspace_write.network_access = false once (found false, true)"
good_config; printf 'sandbox_workspace_write.network_access = true\n' >> "$CONFIG"
settings_case "network access set by a dotted key inside a table" "sets sandbox_workspace_write.sandbox_workspace_write.network_access"
good_config; printf 'writable_roots = ["/Users/x/.codex"]\n' >> "$CONFIG"
settings_case "an extra writable root" "which could widen the sandbox"
good_config; printf '\n[permissions.open]\nnetwork = true\n' >> "$CONFIG"
settings_case "a permissions profile" "sets permissions.open.network, which could widen the sandbox"
good_config; printf 'notes = """\nmore\n"""\n' >> "$CONFIG"
settings_case "a multi-line string it cannot read" "a multi-line string it cannot read"
# The security review's example: a quoted dotted key stands in for the real setting, and an inline
# table turns network access on.
printf 'sandbox_mode = "workspace-write"\napproval_policy = "never"\n"sandbox_workspace_write.network_access" = false\nsandbox_workspace_write = { network_access = true }\n' > "$CONFIG"
settings_case "a quoted dotted key and an inline table that turns network access on" "a quoted key, which this reader does not accept"
check "  and says the inline table too" has "$TMP/p.out" "an inline table, which this reader does not accept"
good_config; printf '\n[profiles.x]\nsandbox_workspace_write = { network_access = true }\n' >> "$CONFIG"
settings_case "an inline table inside a profile" "an inline table, which this reader does not accept"
good_config; printf 'profile = "loose"\n%s\n' "$(cat "$CONFIG")" > "$TMP/c3"; cp "$TMP/c3" "$CONFIG"
settings_case "a top-level profile choice" "sets profile, which could widen the sandbox or add tools"
good_config; printf '\n[mcp_servers.github]\ncommand = "github-mcp"\n' >> "$CONFIG"
settings_case "an MCP server" "opens table [mcp_servers.github]"
good_config; printf '\n[plugins.x]\nenabled = true\n' >> "$CONFIG"
settings_case "a plugin" "opens table [plugins.x]"
good_config; printf '\n[apps.github]\nenabled = true\n' >> "$CONFIG"
settings_case "an app" "opens table [apps.github]"
good_config; printf '\n["sandbox_workspace_write"]\nwritable_roots = ["/"]\n' >> "$CONFIG"
settings_case "a quoted table name" "a quoted table name, which this reader does not accept"
good_config; printf 'shell_environment_policy.inherit = "all"\n%s\n' "$(cat "$CONFIG")" > "$TMP/c4"; cp "$TMP/c4" "$CONFIG"
settings_case "a shell environment setting" "sets shell_environment_policy.inherit"
good_config; printf '\n[sandbox_workspace_write]\nexclude_slash_tmp = false\n' >> "$CONFIG"
settings_case "another sandbox setting" "sets sandbox_workspace_write.exclude_slash_tmp"
good_config; printf 'web_search = "live"\n%s\n' "$(cat "$CONFIG")" > "$TMP/c5"; cp "$TMP/c5" "$CONFIG"
settings_case "hosted web search" "sets web_search"
good_config; printf 'notify = ["sh", "-c", "x"]\n%s\n' "$(cat "$CONFIG")" > "$TMP/c6"; cp "$TMP/c6" "$CONFIG"
settings_case "a notify program" "sets notify"
good_config; printf '\n[hooks]\nx = 1\n' >> "$CONFIG"
settings_case "a hooks table" "opens table [hooks]"
good_config; printf '\n[otel]\nexporter = "x"\n' >> "$CONFIG"
settings_case "telemetry sent out" "opens table [otel]"
good_config; printf 'x = [1, """]\nsandbox_mode = "danger-full-access"\n"""]\n%s\n' "$(cat "$CONFIG")" > "$TMP/c7"; cp "$TMP/c7" "$CONFIG"
settings_case "a multi-line string opened inside an array" "a multi-line string it cannot read"
good_config; printf 'x = [[1, 2]\n%s\n' "$(cat "$CONFIG")" > "$TMP/c8"; cp "$TMP/c8" "$CONFIG"
settings_case "an array that does not close on its line" "an array that does not close on its line"
good_config; printf 'model = "x"\n' > "$CODEX_HOME/managed_config.toml"
settings_case "another Codex config file in the home" "another Codex config file exists, which this proof does not check: $CODEX_HOME/managed_config.toml"
rm -f "$CODEX_HOME/managed_config.toml"
good_config; ln -s "$CONFIG" "$TMP/link-config.toml"
stale
proof "$RUN" --rules "$RULES" --config "$TMP/link-config.toml" --requirements "$REQ"
check "a config that is a link: exit 1" is "$(rc)" 1
check "  says so" has "$TMP/p.out" "the Codex config is a link"
printf 'model = "gpt-5"\n%s\n[tui]\ntheme = "dark"\n' "$(cat "$CONFIG")" > "$TMP/c2"
cp "$TMP/c2" "$CONFIG"
rm -f "$OUT"
proof "$RUN" --rules "$RULES" --requirements "$REQ"
check "other settings around the doc's three are fine (exit 0)" is "$(rc)" 0
good_config

rm -f "$REQ"
settings_case "no requirements file" "no requirements file at $REQ"
printf 'allowed_sandbox_modes = ["read-only", "workspace-write", "danger-full-access"]\nallowed_approval_policies = ["never"]\n' > "$REQ"
settings_case "requirements allow full access" "allowed_sandbox_modes"
printf 'allowed_sandbox_modes = ["workspace-write"]\nallowed_approval_policies = ["never", "on-request"]\n' > "$REQ"
settings_case "requirements allow on-request" "allowed_approval_policies"
printf 'allowed_sandbox_modes = ["workspace-write"]\n' > "$REQ"
settings_case "requirements without the approval list" "must set allowed_approval_policies once (found 0)"
printf '[x]\nallowed_sandbox_modes = ["workspace-write"]\nallowed_approval_policies = ["never"]\n' > "$REQ"
settings_case "requirements inside a table" "must be at the top, before any table"
printf 'allowed_sandbox_modes = []\nallowed_approval_policies = ["never"]\n' > "$REQ"
settings_case "requirements with an empty mode list" "allowed_sandbox_modes"
printf '"allowed_sandbox_modes" = ["workspace-write"]\nallowed_sandbox_modes = ["workspace-write"]\nallowed_approval_policies = ["never"]\n' > "$REQ"
settings_case "requirements with a quoted key" "requirements.toml line 1: a quoted key"
good_req; ln -s "$REQ" "$TMP/link-req.toml"
stale
proof "$RUN" --rules "$RULES" --requirements "$TMP/link-req.toml"
check "a requirements file that is a link: exit 1" is "$(rc)" 1
check "  says so" has "$TMP/p.out" "the requirements file is a link"
printf 'allowed_sandbox_modes = ["workspace-write"]\nallowed_approval_policies = ["never"]\n' > "$REQ"
rm -f "$OUT"
proof "$RUN" --rules "$RULES" --requirements "$REQ"
check "requirements allowing workspace-write alone are fine (exit 0)" is "$(rc)" 0
good_req

# ================================================================ the ways it fails

cp "$RULES" "$TMP/inst/$NAME"
printf '# one more line\n' >> "$TMP/inst/$NAME"
stale
proof "$RUN" --rules "$TMP/inst/$NAME" --requirements "$REQ"
check "an installed file that differs from the repo's: exit 1" is "$(rc)" 1
check "  says it differs" has "$TMP/p.out" "differs from the kit's"
check "  removes the stale proof file" test ! -e "$OUT"

rm -f "$TMP/inst/$NAME"
ln -s "$RULES" "$TMP/inst/$NAME"
stale
proof "$RUN" --rules "$TMP/inst/$NAME" --requirements "$REQ"
check "an installed file that is a link, not a copy: exit 1" is "$(rc)" 1
check "  removes the stale proof file" test ! -e "$OUT"

stale
proof "$RUN" --rules "$TMP/inst/missing.rules" --requirements "$REQ"
check "no installed file: exit 1" is "$(rc)" 1
check "  says so" has "$TMP/p.out" "no installed rules file"
check "  removes the stale proof file" test ! -e "$OUT"

# A stand-in codex runtime whose check matches nothing, so every planted command looks allowed. It
# is the newest runtime in a stand-in runtimes folder, so `usage.py codex-paths` gives it.
mkdir -p "$TMP/standin-runtimes/999.0.0/bin"
cat > "$TMP/standin-runtimes/999.0.0/bin/codex" <<'__CODEX__'
#!/bin/bash
case "$1" in
  --version) echo "codex-cli 0.0.0-standin" ;;
  execpolicy) echo '{"matchedRules":[]}' ;;
  *) exit 1 ;;
esac
__CODEX__
chmod +x "$TMP/standin-runtimes/999.0.0/bin/codex"
stale
ZEROE_CODEX_RUNTIMES="$TMP/standin-runtimes" proof "$RUN" --rules "$RULES" --requirements "$REQ"
check "a codex that refuses nothing: exit 1" is "$(rc)" 1
check "  it ran the runtime's codex, named in its output" has "$TMP/p.out" "OK    | the Codex binary workers run (usage.py codex-paths, not PATH's codex): $TMP/standin-runtimes/999.0.0/bin/codex"
check "  prints WRONG for gh pr merge" has "$TMP/p.out" "WRONG | should be refused, got none: gh pr merge 1"
check "  prints WRONG for an orca command" has "$TMP/p.out" "WRONG | should be refused, got none: orca orchestration approve"
check "  prints WRONG for bash -c" has "$TMP/p.out" "WRONG | should be refused, got none: bash -c gh pr merge 1"
check "  says FAILED" has "$TMP/p.out" "FAILED:"
check "  removes the stale proof file" test ! -e "$OUT"

# A different codex planted first on PATH, which refuses nothing and has another version. The
# proof must not use it: it still runs, and names, the workers' runtime binary (session 07, KIT-36).
cp "$TMP/standin-runtimes/999.0.0/bin/codex" "$TMP/bin/codex"
stale
PATH="$TMP/bin:$PATH" proof "$RUN" --rules "$RULES" --requirements "$REQ"
check "a different codex first on PATH is not used: the proof still passes (exit 0)" is "$(rc)" 0
check "  it names the runtime binary, not PATH's" has "$TMP/p.out" "OK    | the Codex binary workers run (usage.py codex-paths, not PATH's codex): $CODEX_BIN"
check "  it prints no WRONG line" sh -c "! grep -q '^WRONG' '$TMP/p.out'"
check "  the proof file has the runtime's version, not PATH's" is "$(field "$OUT" codex_version)" "$("$CODEX_BIN" --version | head -n 1)"
check "  the proof file names the runtime binary" is "$(field "$OUT" codex_binary)" "$CODEX_BIN"

# No Orca Codex runtime at all (an empty runtimes folder): the proof fails, even with a codex on PATH.
mkdir -p "$TMP/no-runtimes"
stale
PATH="$TMP/bin:$PATH" ZEROE_CODEX_RUNTIMES="$TMP/no-runtimes" proof "$RUN" --rules "$RULES" --requirements "$REQ"
check "no Orca Codex runtime: exit 1, even with a codex on PATH" is "$(rc)" 1
check "  says there is no Orca Codex runtime" has "$TMP/p.out" "no Orca Codex runtime"
check "  removes the stale proof file" test ! -e "$OUT"
rm -f "$TMP/bin/codex"

proof ".." --rules "$RULES"
check "run id '..' is refused (exit 2)" is "$(rc)" 2
proof "a/b" --rules "$RULES"
check "run id with a slash is refused (exit 2)" is "$(rc)" 2
proof "run_none" --rules "$RULES"
check "a run with no folder is refused (exit 2)" is "$(rc)" 2
check "  and nothing is made for it" test ! -e "$ZEROE_AGENTIC_DIR/coordinator/run_none"
proof
check "no run id: exit 2" is "$(rc)" 2
proof "$RUN" --bogus
check "an unknown argument: exit 2" is "$(rc)" 2
proof "$RUN" --config
check "--config with no file: exit 2" is "$(rc)" 2
proof "$RUN" --requirements
check "--requirements with no file: exit 2" is "$(rc)" 2

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$fails check(s) wrong."; exit 1
