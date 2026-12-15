#!/bin/bash
# Exercise the Codex hook envelope and shared guard with only scratch repositories and Orca replies.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
adapter="$here/2026-12-15-codex-guard-adapter.sh"
guard="$here/2026-12-06-guard-hard-rules.sh"
scratch=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-test-codex-guard.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
scratch=$(cd "$scratch" && pwd -P)
repo="$scratch/local repo"
remote="$scratch/disposable.git"
mkdir "$repo" "$scratch/orca-bin" "$scratch/fake-kit"

# Exclude all inherited Git configuration and disallow every transport except local files.
clean_env=(/usr/bin/env -i PATH=/usr/bin:/bin GIT_CONFIG_GLOBAL=/dev/null
  GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file ZEROE_AGENTIC_DIR="$scratch/state"
  ORCA_CLI_BIN_DIR="$scratch/orca-bin")
"${clean_env[@]}" git init -q --bare "$remote"
"${clean_env[@]}" git -C "$repo" init -q -b main
"${clean_env[@]}" git -C "$repo" -c user.name=fixture -c user.email=fixture@example.invalid \
  commit -q --allow-empty -m seed
"${clean_env[@]}" git -C "$repo" branch feature
"${clean_env[@]}" git -C "$repo" remote add origin "$remote"
printf '#!/bin/sh\nprintf "push attempted\\n" >> push-ran\n' >"$repo/.git/hooks/pre-push"
chmod +x "$repo/.git/hooks/pre-push"

cat >"$scratch/orca-bin/orca" <<'STUB'
#!/bin/sh
case "$1 $2" in
  'orchestration worker-list')
    printf '%s\n' '{"ok":true,"result":{"workers":[{"terminal":"term_worker_fixture","terminalState":"active","dispatchId":"ctx_fixture"}]}}' ;;
  'orchestration run-current')
    case "$3 $4" in
      '--from term_coordinator_fixture') printf '%s\n' '{"ok":true,"result":{"runId":"run_fixture"}}' ;;
      *) printf '%s\n' '{"ok":true,"result":{"runId":null}}' ;;
    esac ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$scratch/orca-bin/orca"

passed=0
wrong=0
check() {
  local name=$1
  shift
  if "$@"; then
    printf 'OK    | %s\n' "$name"
    passed=$((passed + 1))
  else
    printf 'WRONG | %s\n' "$name"
    wrong=$((wrong + 1))
  fi
}

payload() {
  /usr/bin/jq -n --arg cwd "$1" --arg command "$2" '{
    session_id: "fixture", turn_id: "turn", transcript_path: null, cwd: $cwd,
    hook_event_name: "PreToolUse", model: "fixture", permission_mode: "bypassPermissions",
    tool_name: "Bash", tool_input: {command: $command}, tool_use_id: "tool"
  }' >"$scratch/input"
}

capture() {
  status=0
  "${clean_env[@]}" ORCA_TERMINAL_HANDLE="$2" /bin/bash -p "$1" \
    <"$scratch/input" >"$scratch/out" 2>"$scratch/err" || status=$?
}

is_allow() { [ "$status" -eq 0 ] && [ ! -s "$scratch/out" ] && [ ! -s "$scratch/err" ]; }
is_deny() {
  [ "$status" -eq 0 ] && [ ! -s "$scratch/err" ] && /usr/bin/jq -es --arg reason "$1" '
    length == 1 and (.[0].hookSpecificOutput | .hookEventName == "PreToolUse"
      and .permissionDecision == "deny" and (.permissionDecisionReason | contains($reason)))
  ' "$scratch/out" >/dev/null
}

is_exact_deny() {
  [ "$status" -eq 0 ] && [ ! -s "$scratch/err" ] && /usr/bin/jq -es --arg reason "$1" '
    . == [{hookSpecificOutput: {
      hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason
    }}]
  ' "$scratch/out" >/dev/null
}

parity() {
  local name=$1 handle=$2 command=$3 reason=$4 fix=${5:-Instead:}
  payload "$repo" "$command"
  capture "$guard" "$handle"
  local guard_status=$status
  if [ -n "$reason" ]; then
    check "$name is denied by the shared guard" is_deny "$reason"
    local shared_reason
    shared_reason=$(/usr/bin/jq -r '.hookSpecificOutput.permissionDecisionReason' "$scratch/out")
  else
    check "$name is allowed by the shared guard" is_allow
  fi
  capture "$adapter" "$handle"
  check "$name preserves the shared guard exit status" test "$status" -eq "$guard_status"
  if [ -n "$reason" ]; then
    check "$name gives corrective guidance" is_deny "$fix"
    check "$name gives identical feedback in both harnesses" is_exact_deny "$shared_reason"
    check "$name keeps fixture inputs out of the reason" absent_private_input
  else
    check "$name is allowed" is_allow
  fi
}
absent_private_input() { ! grep -qE 'private-fixture|term_worker_fixture|term_coordinator_fixture|zeroe-test-codex-guard\.' "$scratch/out"; }

worker=term_worker_fixture
coordinator=term_coordinator_fixture
parity 'git status' "$worker" 'git status' ''
parity 'Git status with a path variable' "$worker" 'git status -- "$file"' ''
parity 'grep for guard text' "$worker" 'rg -- "$pattern" hooks/*.sh' ''
parity 'sed reads a Markdown section' "$worker" "sed -n '/^## Fix round 1\$/,/^## Decisions\$/p' docs/briefs/SESSION-fixture.md" ''
parity 'guard suite shell entry point' "$worker" 'bash hooks/2026-12-06-test-guard.sh' ''
parity 'guard suite with an awk read filter' "$worker" "bash hooks/2026-12-06-test-guard.sh | awk '/^WRONG/ || /KIT-648:|^All .*cases|cases are WRONG|^SKIPPED/'" ''
parity 'Codex app-server help' "$worker" 'codex app-server --help' ''
parity 'Codex app-server startup config check' "$worker" 'codex app-server --print-startup-config' ''
parity 'print Orca routing variable without invoking Orca' "$worker" 'printf "%s\n" "$ORCA_TERMINAL_HANDLE"' ''
parity 'Orca executable discovery' "$worker" 'command -v orca' ''
parity 'Orca automation run status' "$worker" 'orca automations runs --id fixture --json' ''
parity 'Orca automation run status with a filter variable' "$worker" 'orca automations runs --id "$automation" --json' ''
parity 'quoted payload to an ordinary tool' "$worker" 'fixture-tool "$(printf %s data)"' ''
parity 'unknown push destination' "$worker" 'git push origin "$private-fixture"' 'never push to main or prod'
parity 'Codex startup disabling a feature' "$worker" 'codex app-server --disable private-fixture' 'no session turns off the guard'
parity 'privileged command' "$worker" 'sudo -n true' 'no sudo or privilege escalation'
parity 'write outside the repo' "$coordinator" 'touch /outside/private-fixture' "writes outside the repository"
parity 'text into another shell' "$worker" 'orca terminal send --terminal term_private --text private-fixture' 'only the coordinator types'
parity 'terminal command after global flags' '' 'orca --json terminal send --terminal term_private --text private-fixture' 'commands sent to another terminal'
parity 'binding with an unreadable run target' "$coordinator" 'orca orchestration run-use --id "$RUN"' 'may make a session the run'
parity 'worker pull request into main' "$worker" 'gh pr create --base main --title t --body b' ''
parity 'worker pull request into prod' "$worker" 'gh pr create --base prod --title t --body b' 'production' \
  'Instead: open the pull request into main (the default)'
parity 'worker pull request merge' "$worker" 'gh pr merge 7 --merge' 'only the coordinator' \
  'Instead: stop at your open pull request and put your report in its description.'
parity 'worker reporting its own dispatch' "$worker" \
  'orca orchestration send --from term_worker_fixture --type worker_done --subject Done --body Done --task-id task_fixture --dispatch-id ctx_fixture --outcome succeeded' ''
orca_start='orca orchestration worker-start --spec fixture --worktree current --agent claude --json'
parity 'worker starting a worker' "$worker" "$orca_start" 'supervised worker' \
  "Instead: ask your coordinator with 'orca orchestration ask'."
parity 'bound coordinator starting a worker' "$coordinator" "$orca_start" ''
parity 'production deployment' "$coordinator" 'wrangler deploy' 'production' \
  'Instead: stop at the pull request, or use a preview that is not production.'
parity 'protected prod ref' "$worker" 'git push origin feature:prod' 'never push to main or prod'
parity 'implicit push from the tool working directory' "$worker" 'git push origin' 'You are on a protected branch' \
  'Instead: switch to a feature branch, push it by name'
parity 'Orca routing variable mentioned in an Orca command' "$worker" \
  'orca terminal read --terminal "$ORCA_TERMINAL_HANDLE"' 'ORCA_ variables' \
  'Instead: write the value out, for example the terminal handle from your brief'

# Execute only when the hook allows. A positive control proves the local remote and marker work.
push_if_allowed() {
  if is_allow; then "${clean_env[@]}" git -C "$repo" push -q origin "$1"; fi
}
parity 'protected main ref' "$worker" 'git push origin main' 'never push to main or prod'
/usr/bin/jq -r '.hookSpecificOutput.permissionDecisionReason' "$scratch/out"
check 'protected push invocation completed without executing Git' push_if_allowed main
check 'protected push never reached pre-push' test ! -e "$repo/push-ran"
check 'protected main ref is absent on the disposable remote' test -z \
  "$("${clean_env[@]}" git --git-dir="$remote" for-each-ref refs/heads/main)"
parity 'worker feature push' "$worker" 'git push origin feature' ''
check 'allowed feature push completed' push_if_allowed feature
check 'allowed push reached pre-push' test -s "$repo/push-ran"
check 'feature ref arrived on the disposable remote' \
  "${clean_env[@]}" git --git-dir="$remote" show-ref --verify --quiet refs/heads/feature

is_block() {
  [ "$status" -eq 2 ] && [ ! -s "$scratch/out" ] && grep -qF "$1" "$scratch/err"
}

expect_bad_input() {
  capture "$adapter" "$worker"
  check "$1 blocks the tool" is_block 'Codex guard blocked the shell command'
}

for fixture in '' '{' '[]' 'null' '{}'; do
  printf '%s' "$fixture" >"$scratch/input"
  expect_bad_input "invalid envelope [$fixture]"
done
for change in 'del(.tool_name)' '.tool_name = "exec_command"' 'del(.hook_event_name)' \
  'del(.tool_input)' 'del(.tool_input.command)' '.tool_input.command = []' \
  '.tool_input.command = " "' '.tool_input.command = "x\u0000y"' '.tool_input.command = "x\u001fy"' \
  'del(.cwd)' '.cwd = ""' '.cwd = 42' '.cwd = "."' '.cwd += "\u001fother"'; do
  payload "$repo" 'git status'
  /usr/bin/jq "$change" "$scratch/input" >"$scratch/changed"
  mv "$scratch/changed" "$scratch/input"
  expect_bad_input "incomplete or unsupported input [$change]"
done
payload "$repo" 'git status'
printf '\0' >>"$scratch/input"
expect_bad_input 'raw NUL in input'
payload "$repo" 'git status'
printf '{}\n' >>"$scratch/input"
expect_bad_input 'multiple JSON values'
payload "$scratch/missing directory" 'git status'
expect_bad_input 'unavailable cwd'

# Place a fixture guard alongside the adapter to exercise failures without a production override.
fake_adapter="$scratch/fake-kit/$(basename "$adapter")"
fake_guard="$scratch/fake-kit/$(basename "$guard")"
cp "$adapter" "$fake_adapter"
payload "$repo" $'printf "quotes and backslash \\\\ followed by a newline"\ngit status\n'
capture "$fake_adapter" "$worker"
check 'missing adjacent guard blocks' is_block 'the shared guard failed'
printf 'cat > %q\n' "$scratch/received" >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'the full input reaches the guard byte for byte' cmp -s "$scratch/input" "$scratch/received"
check 'empty successful guard output allows the command' is_allow

printf '/usr/bin/python3 -I -c %q\n' '
import os
import stat
import sys

sys.exit(not all(stat.S_ISFIFO(os.fstat(fd).st_mode) for fd in (1, 2)))
' >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'both guard output streams are anonymous pipes' is_allow

printf '%s\n' 'exit 1' >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'nonzero guard failure blocks' is_block 'the shared guard failed'
printf '%s\n' 'kill -KILL "$$"' >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'killed guard blocks' is_block 'the shared guard failed'
printf '%s\n' 'echo broken >&2' >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'guard error on stderr blocks even with exit zero' is_block 'the shared guard reported an error'
printf '%s\n' 'echo "{}"' >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'invalid guard decision blocks' is_block 'the shared guard returned an invalid decision'
printf '%s\n' 'printf "\n"' >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'whitespace-only stdout cannot become an allow' is_block 'the shared guard returned an invalid decision'
guard_prefix='Blocked by the Zeroe hard rules (zeroe-agentic plugin, decision 114). '
fixture_rule='Rule: the guard reads every command a command would run (decision 36, decision 98).'
fixture_tip='Instead: run that command as a command of its own, or put the code in a script file.'
fixture_deny=$(/usr/bin/jq -nc --arg reason "$guard_prefix$fixture_rule $fixture_tip" '{
  hookSpecificOutput: {
    hookEventName: "PreToolUse", permissionDecision: "deny",
    permissionDecisionReason: $reason, additionalContext: "private diagnostic"
  },
  systemMessage: "private diagnostic"
}')
printf 'printf "%%s\\n" %q\n' "$fixture_deny" "$fixture_deny" >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'multiple guard decisions block' is_block 'the shared guard returned an invalid decision'
printf 'printf "%%s\\n" %q\n' "$fixture_deny" >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'JSON denial forwards the rule and its corrective line without private details or extra fields' \
  is_exact_deny "$guard_prefix$fixture_rule $fixture_tip"

fake_decision() {
  local changed
  changed=$(/usr/bin/jq -c "$@" <<<"$fixture_deny")
  printf 'printf "%%s\\n" %q\n' "$changed" >"$fake_guard"
  capture "$fake_adapter" "$worker"
}

fake_decision '.hookSpecificOutput.permissionDecisionReason |= sub(" Instead:.*"; "")'
check 'denial without corrective guidance blocks' is_block 'the shared guard returned an invalid decision'
fake_decision '.hookSpecificOutput.permissionDecisionReason = "unexpected fixture diagnostic"'
check 'invalid reason stays out of the adapter error' is_block 'the shared guard returned an invalid decision'
fake_decision '.hookSpecificOutput.permissionDecisionReason |= sub(", decision 114"; "")'
check 'older guard reason cannot bypass the public message format' is_block 'the shared guard returned an invalid decision'
for change in 'del(.hookSpecificOutput.permissionDecisionReason)' \
  '.hookSpecificOutput.permissionDecisionReason = " \n "' '.hookSpecificOutput.permissionDecisionReason = []' \
  '.hookSpecificOutput.hookEventName = "PostToolUse"' '.hookSpecificOutput.permissionDecision = "allow"'; do
  fake_decision "$change"
  check "invalid guard decision [$change] blocks" is_block 'the shared guard returned an invalid decision'
done

printf 'printf "%%s\\n" %q\n' "$fixture_deny" 'fixture-private-diagnostic' >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'valid JSON followed by unexpected stdout blocks generically' is_block 'the shared guard returned an invalid decision'
printf 'printf "%%s\\n" %q\necho fixture-private-diagnostic >&2\n' "$fixture_deny" >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'guard stderr blocks even when stdout has a valid decision' is_block 'the shared guard reported an error'
printf '%s\n' 'echo "Example Person term_private_fixture private diagnostic" >&2' 'exit 2' >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'guard exit 2 supplies a safe corrective action' is_block 'Ask your coordinator for the approved workflow'
check 'guard exit 2 omits identifiers and diagnostics' test "$(cat "$scratch/err")" = \
  'Codex guard blocked the shell command: the shared guard refused this command. Ask your coordinator for the approved workflow.'
printf '%s\n' 'exit 2' >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'silent guard exit 2 supplies a blocking reason' is_block 'the shared guard failed without a reason'

# Inject a closed reader into the scratch copy while the guard stub tries to deny.
printf 'printf "%%s\\n" %q\n' "$fixture_deny" >"$fake_guard"
for stream in stdout stderr; do
  sed "/^        out, err = guard.communicate()$/i\\
        import os\\
        os.close(guard.$stream.fileno())
" "$adapter" >"$fake_adapter"
  capture "$fake_adapter" "$worker"
  check "failed $stream reader blocks with the capture error" is_block \
    'could not capture the shared guard decision. Ask your coordinator to check the hook.'
done

cp "$adapter" "$fake_adapter"
printf '%s\n' 'printf "\377"' >"$fake_guard"
capture "$fake_adapter" "$worker"
check 'invalid UTF-8 in a guard decision blocks' is_block 'could not capture the shared guard decision'

printf 'RESULT: %s passed, %s wrong.\n' "$passed" "$wrong"
[ "$wrong" -eq 0 ]
