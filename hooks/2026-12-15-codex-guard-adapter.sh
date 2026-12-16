#!/bin/bash
# NOT REGISTERED. hooks/hooks.json does not load this retired adapter.
# Only its test runs it in this repo. For current rules see CLAUDE.md and
# docs/2026-12-06-decisions.md (decision 115).
# Codex sends Bash for both shell tools. The shared guard already speaks its input and output protocol.
set -o pipefail

block() {
  printf 'Codex guard blocked the shell command: %s\n' "$1" >&2
  exit 2
}

input=""
if IFS= read -r -d '' input; then
  block 'invalid PreToolUse input (NUL byte).'
fi

# The shared guard reads Bash strings separated by U+001F. Keep those field boundaries intact.
cwd=$(printf '%s' "$input" | /usr/bin/jq -ers '
  select(length == 1) | .[0] | objects
  | select(.hook_event_name == "PreToolUse" and .tool_name == "Bash")
  | select(.tool_input.command | strings | test("\\S") and (test("[\u0000\u001f]") | not))
  | .cwd | strings | select(startswith("/") and (test("[\u0000-\u001f]") | not))
' 2>/dev/null) || block 'invalid or incomplete Bash PreToolUse input.'
[[ -d "$cwd" && -x "$cwd" ]] || block 'the tool working directory is unavailable.'

guard=$(/usr/bin/dirname -- "${BASH_SOURCE[0]}")/2026-12-06-guard-hard-rules.sh
capture_error='could not capture the shared guard decision. Ask your coordinator to check the hook.'

# Drain both anonymous pipes to EOF before handing the result to jq. Pipefail catches
# capture errors even if the parser could otherwise interpret a partial response.
response=$(
  exec 2>/dev/null || exit 1
  printf '%s' "$input" | /usr/bin/python3 -I -c '
import json
import subprocess
import sys

with subprocess.Popen(
    ["/bin/bash", "-p", sys.argv[1]],
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
) as guard:
    try:
        out, err = guard.communicate()
    except Exception:
        guard.kill()
        raise

json.dump({
    "status": guard.returncode,
    "out": out.decode("utf-8"),
    "err": err.decode("utf-8"),
}, sys.stdout)
sys.stdout.flush()
' "$guard" | /usr/bin/jq -scer '
  # The managed sibling authors the public reason. Require the decision 114 prefix so an
  # older sibling that echoes diagnostics cannot inadvertently hand them to Codex.
  select(length == 1) | .[0] as {$status, $out, $err}
  | if $status == 2 then
    if $err == "" then "the shared guard failed without a reason."
    else "the shared guard refused this command. Ask your coordinator for the approved workflow."
    end
  elif $status != 0 then "the shared guard failed."
  elif $err != "" then "the shared guard reported an error."
  elif $out == "" then "allow"
  else
    (try ($out | fromjson | .hookSpecificOutput) catch null)
    | if type == "object" and .hookEventName == "PreToolUse" and .permissionDecision == "deny"
        and (.permissionDecisionReason | type == "string"
          and startswith("Blocked by the Zeroe hard rules (zeroe-agentic plugin, decision 114). Rule: ")
          and test("Instead: \\S")) then
        {hookSpecificOutput: {
          hookEventName: "PreToolUse", permissionDecision: "deny",
          permissionDecisionReason: .permissionDecisionReason
        }}
      else "the shared guard returned an invalid decision."
      end
  end
'
) || block "$capture_error"

case "$response" in
  allow) exit 0 ;;
  '{'*) printf '%s\n' "$response" || block 'could not return the shared guard decision.' ;;
  '') block "$capture_error" ;;
  *) block "$response" ;;
esac
