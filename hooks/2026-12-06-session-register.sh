#!/bin/bash
# SessionStart and SessionEnd hook for the zeroe-agentic plugin (decision 30).
# Keeps the session register: one line per session start or end, appended to
#   ${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/sessions.jsonl
# A session that started and never ended was cut off: a restart, a crash, a flat battery.
# /restore-sessions reads this file to bring those sessions back.
#
# It records folders, session ids, flags and Orca terminal handles. Never prompts, code,
# conversation text or environment values beyond the Orca handles and the entrypoint named below.
# It only keeps the books, so it never blocks or slows a session: every failure exits 0,
# and a failure it can name goes to register-errors.log beside the register.
# Needs only /bin/ps, /usr/bin/jq and git.
#
# Both lines also carry what /usage-report needs to show what each project costs (decision 26),
# so a session that never ends (a crash) still names its project:
#   project  owner/name from the repo's git remote (origin, else the first one), lower case;
#            the remote's address itself is never kept, and a local-path remote gives none
#   client   the value of a "Client:" line in the repo's CLAUDE.md, or empty. CLAUDE.md is
#            skipped when it is a symlink, and only its first 64 KB are read
#   branch   the git branch name, so a Ledger session-NN-<item>-<slug> branch names its task
# An end line also has:
#   machine  the Mac's name
#   model    the model, when Claude Code's input or the --model flag gives it
# Claude Code gives SessionEnd hooks 1.5 seconds in all, so these are a handful of quick reads.

umask 077
input=$(cat) || exit 0
dir="${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}"
mkdir -p "$dir" 2>/dev/null || exit 0
log_failure() {  # one line, no session content: the time and what failed
  printf '%s session-register: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" 2>/dev/null >> "$dir/register-errors.log"
}
JQ=/usr/bin/jq
[ -x "$JQ" ] || JQ=$(command -v jq) || { log_failure "jq not found"; exit 0; }

# The Claude Code process this session runs in. CLAUDE_PID is set by Claude Code; otherwise
# walk up from the hook's parent to the first process named claude.
pid="${CLAUDE_PID:-}"
if [ -z "$pid" ]; then
  p=$PPID
  for _ in 1 2 3 4; do
    [ -z "$p" ] || [ "$p" -le 1 ] 2>/dev/null && break
    case "$(ps -o comm= -p "$p" 2>/dev/null)" in
      *claude) pid=$p; break ;;
    esac
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
  done
fi
pid_start=""
args=""
if [ -n "$pid" ]; then
  pid_start=$(ps -o lstart= -p "$pid" 2>/dev/null | sed 's/^ *//; s/ *$//')
  args=$(ps -o args= -p "$pid" 2>/dev/null)
fi

# A session a person types into has entrypoint "cli"; a claude -p run has "sdk-cli".
interactive=true
case "${CLAUDE_CODE_ENTRYPOINT:-}" in
  cli) interactive=true ;;
  ?*) interactive=false ;;
esac

# The flags worth giving back on resume. ps joins the arguments with spaces, so this reads them
# only up to the first word that is not an option or an option's value: a prompt typed on the
# command line ends the reading, and flag-like words inside it are never taken as flags. A path
# value that contains spaces is joined back up while the joined path does not exist yet. Orca
# adds its own plugin and MCP flags when it launches claude; those are skipped, not kept.
model="" effort="" perm_mode="" skip_perms=false
set -f
# shellcheck disable=SC2086
set -- $args
set +f
[ $# -gt 0 ] && shift   # the claude program itself
while [ $# -gt 0 ]; do
  w=$1
  case "$w" in
    --) break ;;
    --model=*) model="${w#--model=}" ;;
    --effort=*) effort="${w#--effort=}" ;;
    --permission-mode=*) perm_mode="${w#--permission-mode=}" ;;
    --dangerously-skip-permissions) skip_perms=true ;;
    -p|--print) [ -z "${CLAUDE_CODE_ENTRYPOINT:-}" ] && interactive=false ;;
    --model|--effort|--permission-mode|--resume|-r|--session-id|--fallback-model|--output-format|--input-format|--max-turns|--agent|--agents|--name|--append-system-prompt|--append-system-prompt-file|--system-prompt|--system-prompt-file|--allowedTools|--allowed-tools|--disallowedTools|--disallowed-tools|--tools|--betas|--setting-sources|--permission-prompt-tool|--max-budget-usd|--json-schema)
      v="${2:-}"; shift
      case "$w" in
        --model) model="$v" ;;
        --effort) effort="$v" ;;
        --permission-mode) perm_mode="$v" ;;
      esac ;;
    --plugin-dir|--mcp-config|--settings|--add-dir)
      v="${2:-}"; shift
      n=0
      while [ -n "$v" ] && [ ! -e "$v" ] && [ $# -gt 1 ] && [ "$n" -lt 8 ]; do
        case "$2" in -*) break ;; esac
        v="$v $2"; shift; n=$((n + 1))
      done ;;
    -*) : ;;   # an option with no value, such as --verbose
    *) break ;;   # the first word of a prompt: stop reading
  esac
  shift
done

# owner/name, lower case, from a git remote address, or nothing. The same steps as
# project_from_remote() in skills/usage-report/2026-12-06-usage-report.py; its test checks
# that the two agree.
#   scheme://[user@]host[:port]/.../owner/name[.git]   scheme http, https, ssh, git, git+ssh, ssh+git
#   [user@]host:.../owner/name[.git]                    no slash before the first colon
# Anything else is a local path (or file://) and gives nothing: no project is made up.
project_from_remote() {
  local u=$1 scheme rest path owner name
  u=$(printf '%s' "$u" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
  case "$u" in
    *://*)
      scheme=$(printf '%s' "${u%%://*}" | tr '[:upper:]' '[:lower:]')
      rest=${u#*://}
      case "$scheme" in http|https|ssh|git|git+ssh|ssh+git) ;; *) return 0 ;; esac
      case "$rest" in */*) path=${rest#*/} ;; *) return 0 ;; esac ;;
    *:*)
      case "${u%%:*}" in ""|*/*) return 0 ;; esac
      path=${u#*:} ;;
    *) return 0 ;;
  esac
  while [ "${path%/}" != "$path" ]; do path=${path%/}; done
  path=${path%.git}
  while [ "${path%/}" != "$path" ]; do path=${path%/}; done
  path=$(printf '%s' "$path" | tr -s '/')
  path=${path#/}
  case "$path" in */*) ;; *) return 0 ;; esac
  name=${path##*/}; rest=${path%/*}; owner=${rest##*/}
  case "$owner" in .|..) return 0 ;; esac
  case "$name" in .|..) return 0 ;; esac
  printf '%s/%s' "$owner" "$name" | LC_ALL=C grep -Eq '^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$' || return 0
  printf '%s/%s' "$owner" "$name" | tr '[:upper:]' '[:lower:]'
}

# The project, client and branch on both lines; the machine at session end (decision 26).
project="" client="" machine="" branch=""
event=$(printf '%s' "$input" | "$JQ" -r '.hook_event_name // empty' 2>/dev/null)
if [ "$event" = "SessionEnd" ]; then
  machine=$(scutil --get ComputerName 2>/dev/null || hostname -s 2>/dev/null)
  machine=$(printf '%s' "$machine" | tr -d '\000-\037\177' | cut -c1-64)
fi
if [ "$event" = "SessionEnd" ] || [ "$event" = "SessionStart" ]; then
  cwd=$(printf '%s' "$input" | "$JQ" -r '.cwd // empty' 2>/dev/null)
  case "$cwd" in /*) ;; *) cwd="" ;; esac
  if [ -n "$cwd" ] && [ -d "$cwd" ]; then
    # core.fsmonitor off and no optional locks: a repo's own config must not run anything here
    g() { GIT_OPTIONAL_LOCKS=0 git -c core.fsmonitor=false -C "$cwd" "$@" 2>/dev/null; }
    url=$(g config --get remote.origin.url)
    if [ -z "$url" ]; then
      first=$(g remote | head -n 1)
      [ -n "$first" ] && url=$(g config --get "remote.$first.url")
    fi
    [ -n "$url" ] && project=$(project_from_remote "$url")
    branch=$(g symbolic-ref --short -q HEAD | head -n 1)
    printf '%s' "$branch" | grep -Eq '^[A-Za-z0-9._/-]{1,120}$' || branch=""
    top=$(g rev-parse --show-toplevel)
    [ -n "$top" ] || top=$cwd
    if [ -f "$top/CLAUDE.md" ] && [ ! -L "$top/CLAUDE.md" ]; then
      # "Client: Name", "- **Client:** Name" and the like. A <<placeholder>> counts as empty.
      # A symlinked CLAUDE.md is skipped, and only the first 64 KB are read.
      client=$(head -c 65536 "$top/CLAUDE.md" 2>/dev/null \
        | grep -m 1 -E '^[[:space:]]*([-*][[:space:]]+)?(\*\*)?Client:' 2>/dev/null \
        | sed -E 's/^[[:space:]]*([-*][[:space:]]+)?(\*\*)?Client:(\*\*)?[[:space:]]*//; s/[[:space:]]+$//' \
        | tr -d '\000-\037\177' | cut -c1-80)
      case "$client" in *"<"*|*">"*) client="" ;; esac
    fi
  fi
fi

line=$(printf '%s' "$input" | "$JQ" -c \
  --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --arg project "$project" --arg client "$client" --arg machine "$machine" --arg branch "$branch" \
  --arg pid "$pid" --arg pid_start "$pid_start" \
  --arg model "$model" --arg effort "$effort" --arg perm_mode "$perm_mode" \
  --argjson skip_perms "$skip_perms" --argjson interactive "$interactive" \
  --arg entrypoint "${CLAUDE_CODE_ENTRYPOINT:-}" \
  --arg orca_terminal "${ORCA_TERMINAL_HANDLE:-}" --arg orca_worktree "${ORCA_WORKTREE_ID:-}" \
  '{v: 1, ts: $ts,
    event: (if .hook_event_name == "SessionEnd" then "end" else "start" end),
    session_id: .session_id, cwd: .cwd, transcript_path: .transcript_path,
    source: (.source // null), reason: (.reason // null),
    agent_type: (.agent_type // null),
    pid: $pid, pid_start: $pid_start, interactive: $interactive,
    entrypoint: (if $entrypoint != "" then $entrypoint else null end),
    flags: {model: ((.model // null | if type == "object" then (.id // null) else . end)
                    // (if $model != "" then $model else null end)),
            effort: (if $effort != "" then $effort else (.effort // null) end),
            permission_mode: (if $perm_mode != "" then $perm_mode else (.permission_mode // null) end),
            skip_permissions: $skip_perms},
    orca_terminal: (if $orca_terminal != "" then $orca_terminal else null end),
    orca_worktree: (if $orca_worktree != "" then $orca_worktree else null end)}
   | . + {project: (if $project != "" then $project else null end),
          client: (if $client != "" then $client else null end),
          branch: (if $branch != "" then $branch else null end)}
   | if .event == "end" then
       . + {machine: (if $machine != "" then $machine else null end),
            model: .flags.model}
     else . end' 2>/dev/null) || { log_failure "could not build the register line"; exit 0; }
[ -n "$line" ] || { log_failure "empty register line"; exit 0; }

printf '%s\n' "$line" 2>/dev/null >> "$dir/sessions.jsonl" || log_failure "could not append to sessions.jsonl"
exit 0
