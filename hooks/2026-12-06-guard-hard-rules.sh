#!/bin/bash
# NOT REGISTERED. hooks/hooks.json does not load this script. It checks no
# commands automatically in sessions started on the current kit.
# These rules are historical. See CLAUDE.md and docs/2026-12-06-decisions.md
# (decision 115) for current rules. One caller remains outside tests and rollback:
# post-review.sh asks whether this session may post a requested review's comment.
#
# Hard-rule guard for the zeroe-agentic plugin (decisions 21, 23 and 36).
#
# While registered, Claude Code ran this before Bash and the Skill tool and sent
# the hook input as JSON on stdin. To refuse, this script prints a PreToolUse "deny" with the
# rule and what to do instead, then exits 0. To allow, it exits 0 and prints nothing.
# Any other exit (a crash, bad JSON, a timeout) was a failure. hooks/hooks.json set
# onFailure to "block", so a broken guard blocked the command.
#
# hooks/hooks.json passed one word per handler (push, merge ...). The guard ignored it.
# It kept Claude Code from dropping a handler as a duplicate.
#
# Runs under Bash 3.2 (the one macOS ships) and uses /usr/bin/jq. Git, gh and Orca provide
# lookups. The write checks resolve destinations with Python before comparing paths.
# It reads the command text only. It cannot see inside a script file, an alias or a function.
# That is why the pre-push hook sits behind it. GitHub's own branch rules do not: GitHub Free
# does not enforce them on private repos.
#
# Who is asking (decision 36). Workers and the coordinator share one GitHub login on the same Mac,
# so the guard asks Orca instead. Every session Orca starts has ORCA_TERMINAL_HANDLE in its
# environment, and this hook inherits the session's environment, which a command cannot change.
# It is a list of who is allowed: a merge, and any pull request or issue comment or review, is
# allowed only to a run's coordinator: a session whose handle is set, that Orca reports bound to a
# run as its coordinator ('orca orchestration run-current'), and that Orca's worker list does not
# show as a worker that is not released; or a bot the owner trusts (decision 110) that Orca reports
# bound to a run. A trusted bot has no handle; it is known only by the name Orca's 'bot list' gives
# its own session ("self"), listed in the owner's profile (trustedBots), with no worker on its
# session (trusted_bot_state). Everything else is refused, and so is any failure to ask Orca. A worker may run only the orca commands it needs, so it cannot open a new terminal,
# type into another one, or bind itself to a run. For every session, the guard reads the command
# that 'orca terminal create', 'split' and 'send' would run, refuses addresses and GraphQL
# queries hidden in a variable, and refuses commands that set, unset or strip ORCA_ variables or
# the whole environment around claude, gh or orca. A new claude session inherited the handle
# and loaded this guard, so a worker stayed a worker. No session could start claude with a
# flag or environment variable that turned off its hooks, plugins or user settings.
# The coordinator and a person could start claude with bypass permissions because the guard
# still ran there. A worker could not (decision 97). A bypass start had to be the whole
# command or the coordinator's restart.
#
# Who may become the coordinator (KIT-11, gap G31). Binding a terminal to a run is what makes it
# the coordinator above. Three orca commands bind the caller: 'orchestration run-use', 'run-create'
# (and its retired names 'run' and 'coordinator-start'), and 'worker-start' when no run is bound.
# Only the coordinator and its verified round startup may bind (decision 114):
#  - the coordinator itself: it may run-use its own run again, create a run, and start workers;
#  - a /coordinate round that a round automation started, and only with 'run-use': Orca must show
#    that this terminal's process ('terminal show') is the one the automation's newest run opened
#    ('automations runs', status 'dispatched'), and that the automation's prompt is exactly
#    '/coordinate <the same run id>'.
# A trusted bot has coordinator powers once Orca reports it bound to the run.
# Every other session, a worker or not, and any other session with no handle, is refused all
# three, and so is any session when Orca cannot be asked. The owner binds by hand instead, typing
# the command with '!' in the session: '! orca orchestration run-use --id <run id>' to make it a
# run's coordinator, or '! orca orchestration run-create ...' when there is no coordinator at all
# (a brand-new setup). Only the coordinator (a bound trusted bot included) may create, edit, run,
# remove or cancel an automation whose prompt starts a round, or make one with any word that names
# coordinate or cannot be read.
# Through a wrapper (xargs, env, find -exec ...) the words the guard reads may not be the words orca
# gets, and a placeholder can stand for any of them, so there a session other than the coordinator
# may run only the four automation reads (list, show, runs, trigger-options). The same holds when a
# word of the command is one the shell expands later ($S, $(...), a backtick, {a,b}, a glob or a
# glob group such as r(un) or (run)), outside the --body, --subject, --question or --note of a
# typed orchestration send, ask or task-update.
# A wrapper the guard does not know is not covered.
#
# hooks/hooks.json ran the guard on every Bash command. The guard gates itself: a command with
# none of the words its rules act on, read as typed and with quotes, backslashes and case removed
# (g''h, "gh", \gh and GH all read as gh), is allowed at once. It also refuses a command whose
# program it cannot name when it can reach a protected operation. Expansions in ordinary data
# arguments are allowed. Commands after if, then, do, !, {, xargs and find -exec are also read.
#
# What the guard could and could not stop (the threat model, decision 36). It checked each command an
# agent typed. It stopped honest mistakes and simple prompt injection, including a single typed
# command that hides a merge or a review comment. It cannot stop an agent that deliberately
# writes a script file and runs it, or reads another process's environment: on one macOS user,
# every agent can do both. A claude started from inside a script file, with any flag, is the
# same admitted gap. Nor can it stop a fake 'orca' or 'gh' put in a folder on PATH that the agent
# can write to; the guard looks for orca in ORCA_CLI_BIN_DIR first for that reason, nor a
# program reached through a wrapper it does not know. The backstop is the independent review of
# every diff, where any loosening of this guard is a blocking finding. The planned next step is the
# plan task "Lock prod on GitHub, and give bots and workers their own identity" (decision 46):
# a ruleset on prod now, and separate GitHub identities for bots and workers later.

JQ=/usr/bin/jq
SEP=$'\x1f'          # marks the end of one command in the token list
REASON=""            # set by a rule that refuses
DEPTH=0              # how deep we are inside bash -c / eval
CURDIR=""            # the directory the command runs in, followed through "cd"
CURDIR_OK=1          # 0 when we can no longer tell the directory (cd to a variable, cd -)
BRANCH_NOW=""        # the branch an earlier git checkout/switch in this command moved to ("?" = detached)
CMD=""               # the whole command text, as Claude Code sent it
WORKER_STATE=""      # yes, no or unknown, once Orca has been asked (see worker_state)
MY_DISPATCHES=" "    # the Dispatch IDs Orca lists on this session's terminal, space-separated
TA_VIA=""            # set by tool_args: the wrapper the program was reached through, if any
VIA_WRAPPED=0        # above 0 while the guard reads a command that find -exec, or a shell reached through a
                     # wrapper (xargs -I can rewrite its script), runs: its arguments may not be the ones typed
COORD_STATE=""       # yes, no or unknown, once Orca has been asked (see coordinator_state)
COORD_RUN=""         # the run Orca reports bound to this terminal, when COORD_STATE is yes
LOOKUP_STATE=""      # set by worker_lookup: yes, no or unknown for the handle it was given
LOOKUP_IDS=" "       # set by worker_lookup: that handle's Dispatch IDs
CMD_WORDS=""         # every word of the whole command, quotes removed, space-separated
CMD_SPACED=" "       # set by scan_whole_command: variables set to a value with a space that may name a guarded program
RED_TARGETS=" "      # set by check_command: the places in W of words that are a bare redirection's target
W_GROUP=0            # set by check_command: 1 when W ends at a ( ) glob group
W_GCUT=0             # set by check_command: 1 when that group cuts W's last word (orc(a))
PROG_I=-1            # set by tool_args: the place in W of the program word, -1 when there is none
W_GLOBS=" "          # set by check_command: the places in W of words that hold an unquoted * ? [ or {
W_DOLS=" "           # set by check_command: the places in W of words that hold an unquoted $ or backtick (session 43)
W_DQDOLS=" "         # set by check_command: the places in W of words that hold a $ or backtick inside double quotes
STDIN_TEXT=""        # set by check_command: the text of every heredoc in the line (session 43)
RESTART_OK=0         # 1 while rule_orca_commands reads the --command of a lone 'orca terminal create' (KIT-104)
RESTART_CMD=""       # that --command value

# ---------------------------------------------------------------- output

deny() {   # $1 = reason. Print the refusal and stop.
  "$JQ" -n --arg reason "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}'
  exit 0
}

# Denials are user-facing in both harnesses. Compose them from fixed text and checked, finite
# labels only. Keep command text, paths, profile names and service output out of them.
refuse() {   # $1 = fixed reason with a rule and an Instead instruction
  local msg=${1//\{owner\}/the owner}
  REASON="Blocked by the Zeroe hard rules (zeroe-agentic plugin, decision 114). $msg"
  return 1
}

# ---------------------------------------------------------------- reading the command

# Split a command into words and commands. Fills TOKENS: words, with SEP between commands.
# Handles quotes, backslashes, comments, heredoc bodies, and the separators
# ; & | ( ) ` and newline. It does not run or expand anything.
# TOK_GLOBAT: the places in TOKENS of words that hold an unquoted * ? [ or {, which the shell may
# expand into other words, such as a file named --bare (KIT-104, security review N2).
_cur=""; _have=0; _glob=0; _dol=0; _dqdol=0; _qt=0   # _qt: the word holds a quote or backslash
# (#121 cut at '>' only when _qt was 0; session 43's word_cut_ok cuts a quoted plain word too, as the
# shell does, so _qt is no longer read. It is still kept up to date for a later rule.)
# HD_BAD (session 43, security review 3): a heredoc whose end word the guard cannot read as the
# shell does ($'EOF', $"EOF", or none). Set by tokenize and dq_sub_body, never lowered; check_command
# refuses the line.
HD_BAD=0
# NUMGLOB (security review 4): a plain word joined to a zsh number range (main<1-2>), which bash
# reads as the word and redirections. Set by tokenize, never lowered; read by rule_number_range.
NUMGLOB=0
flush_word() {
  if [ "$_have" -eq 1 ]; then
    [ "$_glob" -eq 1 ] && TOK_GLOBAT+="${#TOKENS[@]} "
    [ "$_dol" -eq 1 ] && TOK_DOLAT+="${#TOKENS[@]} "
    [ "$_dqdol" -eq 1 ] && TOK_DQDOLAT+="${#TOKENS[@]} "
    TOKENS+=("$_cur")
  fi
  _cur=""; _have=0; _glob=0; _dol=0; _dqdol=0; _qt=0
}
# word_cut_ok: called by tokenize at an unquoted < or > (it reads tokenize's s, i, wstart, _cur and
# _have). 0 when the word so far ends there, as the shell reads x>file as x and >file: the word is
# plain once its quotes are removed (letters, digits and / . _ - : @ = + , %), not all digits
# (2>file), not before a ( (x>(cmd) is a process substitution), and starts after a blank, ; & |
# or the start, never after a ( ) or backtick (fix round 2 of PR #121, R2-B1; quoted words, session 43).
word_cut_ok() {
  local ch
  [ "$_have" -eq 1 ] || return 1
  [ "${s:$((i + 1)):1}" != "(" ] || return 1
  [[ $_cur =~ ^[A-Za-z0-9/._:@=+,%-]+$ ]] || return 1
  [[ $_cur =~ ^[0-9]+$ ]] && return 1
  [ "$wstart" -le 0 ] && return 0
  ch=${s:$((wstart - 1)):1}
  case "$ch" in ' '|$'\t'|$'\n'|';'|'&'|'|') return 0 ;; esac
  return 1
}
tokenize() {   # $1 = command text
  TOKENS=(); TOK_GROUP=0; TOK_GSEP=" "; TOK_GCUT=" "; TOK_TSEP=" "; TOK_SUBS=(); TOK_SUBAT=(); TOK_GLOBAT=" "; TOK_DOLAT=" "; TOK_DQDOLAT=" "
  TOK_HDOPEN=0; TOK_HDTEXT=""; TOK_CASEDQ=0
  _cur=""; _have=0; _glob=0; _dol=0; _dqdol=0; _qt=0
  local s=$1 n=${#1} i=0 c q="" j k len line cmpline body ch sub_end=0 tick=0
  local hd_delim="" hd_strip=0 hd_pending=0 hd_q=0 hd_unq=0 opener=1   # opener: did the last SEP start a command (not a ) or backtick)?
  local tq=0   # a quote, backslash, comment or heredoc met inside a backtick body (see the end)
  local wstart=0   # where the current word starts in s (for the < and > cuts below)
  while [ "$i" -lt "$n" ]; do
    c=${s:i:1}
    [ "$_have" -eq 0 ] && wstart=$i
    if [ "$q" = "" ] && [ "$tick" -eq 1 ]; then
      case "$c" in "'"|'"'|'\'|'#'|'<'|'$') tq=1 ;; esac
    fi
    if [ "$q" = "'" ]; then
      if [ "$c" = "'" ]; then q=""; else _cur+=$c; fi
    elif [ "$q" = "\$'" ]; then   # $'...': the shell reads backslash escapes such as \n, octal \143, \x63, \u and \cC
      # Fail closed (security reviews 9 and 10): \n \t \r, \\ \' \", the Escape key (\e, \E), a
      # \xHH (one or two hex digits) and an octal \NNN (one to three digits, not starting with 0)
      # are decoded exactly, as bash and zsh do, so $'\x6frca' reads as orca. Any other escape
      # (\u, \U, \c, \0..., unknown ones), and a value of 0, 1, 127 or above 127 (bash ends the
      # string at 0 and uses 1 and 127 inside), leaves a '$' in the word, which the rules read as
      # a word the guard cannot read, as they do $S.
      if [ "$c" = "'" ]; then
        q=""
      elif [ "$c" = '\' ] && [ $((i + 1)) -lt "$n" ]; then
        i=$((i + 1)); ch=${s:i:1}
        case "$ch" in
          n) _cur+=$'\n' ;;
          t) _cur+=$'\t' ;;
          r) _cur+=$'\r' ;;
          e|E) _cur+=$'\x1b' ;;
          '\'|"'"|'"') _cur+=$ch ;;
          x|[1-7])
            if [ "$ch" = x ]; then
              j=${s:$((i + 1)):2}; j=${j%%[!0-9A-Fa-f]*}; len=${#j}; [ -n "$j" ] && j=$((16#$j))
            else
              j=${s:i:3}; j=${j%%[!0-7]*}; len=$((${#j} - 1)); j=$((8#$j))
            fi
            if [ -n "$j" ] && [ "$j" -ge 2 ] && [ "$j" -le 126 ]; then
              printf -v ch "\\x$(printf '%02x' "$j")"; _cur+=$ch; i=$((i + len))
            else
              _cur+='$'
            fi ;;
          *) _cur+='$' ;;
        esac
      else
        _cur+=$c
      fi
    elif [ "$q" = '"' ]; then
      if [ "$c" = '"' ]; then
        q=""
      elif [ "$c" = '\' ] && [ $((i + 1)) -lt "$n" ]; then
        i=$((i + 1)); [ "${s:i:1}" = $'\n' ] || _cur+=${s:i:1}   # \+newline is a line continuation: the shell drops both (security review 8)
      else
        # Review 15: a $(...) or backtick inside double quotes still runs. The word keeps its text,
        # as before, so every rule reads what main read, and the body is cut out (TOK_SUBS) to be
        # read as a command of its own (tokenize_all). A body found inside one already cut is
        # read when that body is.
        if [ "$i" -ge "$sub_end" ]; then
          # $(( ... )) is arithmetic, not a command, when its inner ( closes just before its last
          # ): only a $( ) or backtick inside it runs, and the loop finds those as it goes on.
          # Otherwise, as in $((gh ...) ), the shell reads a command (security review 15).
          ch=""
          if [ "$c" = '$' ] && [ "${s:$((i + 1)):2}" = "((" ]; then
            dq_sub_body "$s" $((i + 3)) paren; [ "${s:$DQ_END:1}" = ")" ] && ch=arith
          fi
          if [ -n "$ch" ]; then
            :
          elif [ "$c" = '$' ] && [ "${s:$((i + 1)):1}" = "(" ]; then
            dq_sub_body "$s" $((i + 2)) paren; sub_end=$DQ_END
            TOK_SUBS+=("$DQ_BODY"); TOK_SUBAT+=("${#TOKENS[@]}")
            body_has_case "$DQ_BODY"
          elif [ "$c" = '`' ]; then
            dq_sub_body "$s" $((i + 1)) tick; sub_end=$DQ_END
            TOK_SUBS+=("$DQ_BODY"); TOK_SUBAT+=("${#TOKENS[@]}")
          fi
        fi
        case "$c" in '$'|'`') _dqdol=1 ;; esac
        _cur+=$c
      fi
    else
      case "$c" in
        "'") q="'"; _have=1; _qt=1 ;;
        '"') q='"'; _have=1; _qt=1 ;;
        '$')
          if [ "${s:$((i + 1)):1}" = "'" ]; then q="\$'"; i=$((i + 1)); _qt=1; else _cur+=$c; _dol=1; fi
          _have=1 ;;
        '\')
          _qt=1
          if [ $((i + 1)) -lt "$n" ]; then
            i=$((i + 1))
            # \+newline is a line continuation: the shell drops both and joins the halves, so run-\+newline+use
            # is the one word run-use (security review 8).
            if [ "${s:i:1}" != $'\n' ]; then _cur+=${s:i:1}; _have=1; fi
          fi ;;
        ' '|$'\t') flush_word ;;
        '#')
          if [ "$_have" -eq 0 ]; then   # a comment: skip to the end of the line
            while [ $((i + 1)) -lt "$n" ] && [ "${s:$((i + 1)):1}" != $'\n' ]; do i=$((i + 1)); done
          else
            _cur+=$c
          fi ;;
        $'\n')
          flush_word; TOKENS+=("$SEP"); opener=1
          if [ "$hd_pending" -eq 1 ]; then   # skip the heredoc body, up to its closing line
            hd_pending=0; k=$((i + 1)); j=$k
            while :; do
              # Session 43: a heredoc with no end line is refused (check_command): the shell and
              # the guard may disagree on where it ends.
              if [ "$k" -ge "$n" ]; then TOK_HDOPEN=1; i=$n; break; fi
              body=${s:k}; line=${body%%$'\n'*}; len=${#line}; cmpline=$line
              if [ "$hd_strip" -eq 1 ]; then
                while [ "${cmpline:0:1}" = $'\t' ]; do cmpline=${cmpline:1}; done
              fi
              if [ "$cmpline" = "$hd_delim" ]; then i=$((k + len - 1)); break; fi
              k=$((k + len + 1))
            done
            # Session 43 (S11): the body is kept as text fed to the command (TOK_HDTEXT), and an
            # unquoted body's $( ) and backticks are read as commands of their own.
            body=${s:j:$((k - j))}
            TOK_HDTEXT+="$body"$'\n'
            [ "$hd_unq" -eq 1 ] && hd_body_subs "$body"
            hd_unq=0
          fi ;;
        '`') _cur+='$'; _have=1; _dol=1; flush_word; TOKENS+=("$SEP"); opener=0   # a command substitution: leave a '$' so a target made by it reads as unknown
          # TOK_TSEP: the SEP a closing backtick leaves, so the '$' it put on the body's last word
          # is known for what it is (scan_whole_command, QA review 15 N4).
          [ "$tick" -eq 1 ] && TOK_TSEP+="$((${#TOKENS[@]} - 1)) "
          tick=$((1 - tick)) ;;
        '(')   # zsh (and bash with extglob) reads r(un), r@(un) or (run) in an argument as a glob
          # group. The word is cut here as before, so every rule reads what main read; TOK_GROUP
          # records the group for rule_orca_binding (security reviews 4 and 5), and TOK_GSEP the
          # place of the SEP it leaves, so the command it cuts is known (W_GROUP, review 11). Not a
          # group: the empty () of a function, $( <( >( and a ( that starts a command (a subshell).
          ch=0
          if [ "${s:$((i + 1)):1}" != ")" ]; then
            if [ "$_have" -eq 1 ]; then
              case "$_cur" in *'$'|*'<'|*'>') ;; *) ch=2 ;; esac   # 2: the group cuts a word
            elif [ "${#TOKENS[@]}" -gt 0 ]; then
              # A ( after shell words that start a command (the list in _tool_args, plus time) is a
              # subshell, but only when those words stand at a command's start: in an argument,
              # 'orca orchestration --objective if (run)-create', 'if' is a plain word (security review 6).
              j=$((${#TOKENS[@]} - 1))
              while [ "$j" -ge 0 ]; do
                { is_shell_word "${TOKENS[$j]}" || [ "${TOKENS[$j]}" = time ]; } || break
                j=$((j - 1))
              done
              # The SEP a ) or backtick leaves does not start a command: in 'orca x < <(true) (run)-create'
              # the group is still an argument (security review 7).
              if [ "$j" -ge 0 ] && { [ "${TOKENS[$j]}" != "$SEP" ] || [ "$opener" -eq 0 ]; }; then ch=1; fi
            fi
          fi
          flush_word; TOKENS+=("$SEP"); opener=1
          if [ "$ch" != 0 ]; then TOK_GROUP=1; TOK_GSEP+="$((${#TOKENS[@]} - 1)) "; fi
          if [ "$ch" = 2 ]; then TOK_GCUT+="$((${#TOKENS[@]} - 1)) "; fi ;;
        ';'|'&'|'|') flush_word; TOKENS+=("$SEP"); opener=1 ;;
        ')') flush_word; TOKENS+=("$SEP"); opener=0 ;;
        '<')
          if [ "${s:i:2}" = "<<" ] && [ "${s:i:3}" != "<<<" ]; then   # heredoc: remember its closing word
            flush_word
            j=$((i + 2)); hd_strip=0
            if [ "${s:j:1}" = "-" ]; then hd_strip=1; j=$((j + 1)); fi
            while [ "${s:j:1}" = " " ] || [ "${s:j:1}" = $'\t' ]; do j=$((j + 1)); done   # security review 3, B2: a tab too
            # Session 43 (KIT-134, S13): the end word is read as the shell reads it, quotes and
            # backslashes removed wherever they stand (E\OF and E"O"F end at EOF). Any quote makes
            # the body plain text; without one, the shell runs the body's $( ) and backticks.
            hd_delim=""; hd_q=0
            while [ "$j" -lt "$n" ]; do
              ch=${s:j:1}
              case "$ch" in
                # Security review 4 (R4-B1): the shell takes $( ) (bash) or E(x) (zsh) into the end
                # word, where the guard would stop at the (, so an end word cut at ( is refused.
                '(') HD_BAD=1; break ;;
                ' '|$'\t'|$'\n'|';'|'&'|'|'|')'|'<'|'>') break ;;
                # Security review 3, B1: the shell decodes $'EOF' and $"EOF" to EOF, which the
                # guard does not, so such an end word is refused (HD_BAD) rather than misread.
                '$') case "${s:$((j + 1)):1}" in "'"|'"') HD_BAD=1 ;; esac; hd_delim+=$ch ;;
                "'"|'"')
                  hd_q=1; j=$((j + 1))
                  while [ "$j" -lt "$n" ] && [ "${s:j:1}" != "$ch" ]; do hd_delim+=${s:j:1}; j=$((j + 1)); done ;;
                '\') hd_q=1; j=$((j + 1)); hd_delim+=${s:j:1} ;;
                *) hd_delim+=$ch ;;
              esac
              j=$((j + 1))
            done
            if [ -n "$hd_delim" ]; then hd_pending=1; [ "$hd_q" -eq 0 ] && hd_unq=1; else HD_BAD=1; fi
            i=$((j - 1))
          elif [ "${s:i:3}" = "<<<" ]; then   # a here-string: take all three, so the second '<' never starts a heredoc (security review 10)
            if [ "$_have" -eq 1 ] && [[ ! $_cur =~ ^[0-9]*$ ]]; then flush_word; fi   # session 43: x<<<y is x and <<<y
            _cur+='<<<'; _have=1; i=$((i + 2))
          else
            # Session 43 (new-6): HEAD:main</dev/null is the word HEAD:main and a redirection, as
            # the shell reads it; 0<file and <file stay one word. So does zsh's number glob
            # (run-<->, or<1-9>ca), which the program and command-word rules refuse whole, and a
            # word that is not plain, as for '>' below.
            if word_cut_ok; then
              # Security review 4 (R4-B2): bash reads main<1-2>:x as main and two redirections,
              # zsh as one word, so the guard keeps it whole and marks the line (NUMGLOB) for
              # rule_number_range.
              if [[ ${s:i} =~ ^[\<][0-9]*-[0-9]*[\>] ]]; then NUMGLOB=1; else flush_word; fi
            fi
            _cur+=$c; _have=1
          fi ;;
        '*'|'?'|'['|'{') _cur+=$c; _have=1; _glob=1 ;;
        '>')   # x>file is the word x and the redirection >file, as the shell reads it; 2>file, >>file,
               # 2>>file and <>file stay one word (KIT-104, security review 2 of fix round 1).
          # Fix round 2 (R2-B1): a '>' is not always a redirection: ${x#>}deploy.yml is one word
          # (deploy.yml), zsh's x<1->:main is a number glob. So the word is cut only when all of
          # it is plain (letters, digits and / . _ - : @ = + , %), unquoted, not all digits, and
          # starts after a blank, ; & | or the start, never after a ( ) or backtick. Otherwise the
          # whole word is kept, as main read it. x>(cmd) is a process substitution joined to the
          # word, not a redirection, so it is not cut either (security review, fix round 2).
          # Session 43 (new-6): a quoted plain word is cut too ("HEAD:main">/dev/null pushes to
          # main); the word's start is taken from wstart, so its quotes do not throw the count off.
          if word_cut_ok; then flush_word; fi
          _cur+=$c; _have=1 ;;
        *) _cur+=$c; _have=1 ;;
      esac
    fi
    i=$((i + 1))
  done
  flush_word
  # TOK_TSEP lets a closing backtick's '$' be dropped, so it must name only real closing backticks.
  # The shell ends a backtick body at its first plain backtick, whatever quotes come before it,
  # and a double-quoted $( ) can hold a " this loop reads as closing the word; either can make
  # this loop count backticks differently from the shell. So when a quote, backslash, comment or
  # heredoc was met inside a backtick body, or a double-quoted word held a $( ) or backtick,
  # no backtick is taken as closing, and every '$' stays, as on main (security review 15).
  if [ "$tq" -eq 1 ] || [ "${#TOK_SUBS[@]}" -gt 0 ]; then TOK_TSEP=" "; fi
}

# dq_sub_body, $1 = text, $2 = where the body starts (after '$(' or the backtick), $3 = paren or
# tick. Sets DQ_BODY to the body and DQ_END to the place after its closing ) or backtick (the
# text's end when there is none, so an unclosed body is read to the end). In a $( ) body, quotes,
# backslashes, backticks and comments are skipped as the shell skips them, and ( ) are counted.
# In a backtick body, \$ \` \\ and \" lose their backslash, as the shell reads them.
DQ_BODY=""; DQ_END=0
# Session 43 (KIT-134, S12): a case pattern's ) inside a double-quoted $( ) ends the body early for
# dq_sub_body, which counts parentheses, so the rest would be read as text. Such a body is refused
# (TOK_CASEDQ, check_command).
body_has_case() { [[ " $1 " =~ [^A-Za-z0-9_]case[^A-Za-z0-9_] ]] && TOK_CASEDQ=1; return 0; }
# hd_body_subs, $1 = the body of a heredoc whose end word is unquoted (S11). The shell runs its
# $( ) and backticks; quotes in it are plain text. Each body found is added to TOK_SUBS, so
# check_command reads it as a command of its own. $(( )) is arithmetic and is read through.
hd_body_subs() {
  local b=$1 m=${#1} p=0 c
  while [ "$p" -lt "$m" ]; do
    c=${b:p:1}
    case "$c" in
      '\') p=$((p + 2)); continue ;;
      '$')
        if [ "${b:$((p + 1)):1}" = "(" ]; then
          if [ "${b:$((p + 2)):1}" = "(" ]; then
            dq_sub_body "$b" $((p + 3)) paren
            if [ "${b:$DQ_END:1}" = ")" ]; then p=$((p + 3)); continue; fi
          fi
          dq_sub_body "$b" $((p + 2)) paren
          TOK_SUBS+=("$DQ_BODY"); TOK_SUBAT+=("${#TOKENS[@]}"); body_has_case "$DQ_BODY"
          p=$DQ_END; continue
        fi ;;
      '`')
        dq_sub_body "$b" $((p + 1)) tick
        TOK_SUBS+=("$DQ_BODY"); TOK_SUBAT+=("${#TOKENS[@]}")
        p=$DQ_END; continue ;;
    esac
    p=$((p + 1))
  done
}
dq_sub_body() {
  local s=$1 k=$2 kind=$3 n=${#1} c depth=1 prev=" " out="" hd="" hds=0 line body len
  while [ "$k" -lt "$n" ]; do
    c=${s:k:1}
    if [ "$kind" = paren ]; then
      # Security review 15: $'...' reads backslash escapes, so $'\'' holds a quote; and a heredoc's
      # text (<<EOF or <<'EOF', up to its end line) is not shell code, so its quotes, # and ) do
      # not move the body's end.
      if [ "$c" = '$' ] && [ "${s:$((k + 1)):1}" = "'" ]; then
        k=$((k + 2))
        while [ "$k" -lt "$n" ] && [ "${s:k:1}" != "'" ]; do [ "${s:k:1}" = '\' ] && k=$((k + 1)); k=$((k + 1)); done
        prev="'"; k=$((k + 1)); continue
      fi
      if [ "$c" = '<' ] && [ "${s:$((k + 1)):1}" = '<' ] && [ "${s:$((k + 2)):1}" != '<' ]; then
        k=$((k + 2)); hds=0
        [ "${s:k:1}" = '-' ] && { hds=1; k=$((k + 1)); }
        while [ "${s:k:1}" = ' ' ] || [ "${s:k:1}" = $'\t' ]; do k=$((k + 1)); done
        hd=""
        while [ "$k" -lt "$n" ]; do
          case "${s:k:1}" in '(') HD_BAD=1; break ;; ' '|$'\t'|$'\n'|';'|'&'|'|'|'<'|'>'|')') break ;; "'"|'"'|'\') ;; *) hd+=${s:k:1} ;; esac   # '(': security review 4
          case "${s:k:2}" in "\$'"|'$"') HD_BAD=1 ;; esac   # security review 3, B1
          k=$((k + 1))
        done
        [ -z "$hd" ] && HD_BAD=1
        prev=x; continue
      fi
      if [ "$c" = $'\n' ] && [ -n "$hd" ]; then
        k=$((k + 1))
        while :; do
          if [ "$k" -ge "$n" ]; then break; fi
          body=${s:k}; line=${body%%$'\n'*}; len=${#line}
          if [ "$hds" -eq 1 ]; then while [ "${line:0:1}" = $'\t' ]; do line=${line:1}; done; fi
          if [ "$line" = "$hd" ]; then k=$((k + len)); break; fi
          k=$((k + len + 1))
        done
        hd=""; prev=x; continue
      fi
    fi
    if [ "$kind" = tick ]; then
      if [ "$c" = '\' ] && [ $((k + 1)) -lt "$n" ]; then
        case "${s:$((k + 1)):1}" in '$'|'`'|'\'|'"') out+=${s:$((k + 1)):1} ;; *) out+="$c${s:$((k + 1)):1}" ;; esac
        k=$((k + 2)); continue
      fi
      if [ "$c" = '`' ]; then DQ_BODY=$out; DQ_END=$((k + 1)); return 0; fi
      out+=$c; k=$((k + 1)); continue
    fi
    case "$c" in
      '\') k=$((k + 1)) ;;
      "'") k=$((k + 1)); while [ "$k" -lt "$n" ] && [ "${s:k:1}" != "'" ]; do k=$((k + 1)); done ;;
      '"'|'`')
        k=$((k + 1))
        while [ "$k" -lt "$n" ] && [ "${s:k:1}" != "$c" ]; do [ "${s:k:1}" = '\' ] && k=$((k + 1)); k=$((k + 1)); done ;;
      '#') case "$prev" in ' '|$'\t'|$'\n'|';'|'&'|'|'|'(') while [ $((k + 1)) -lt "$n" ] && [ "${s:$((k + 1)):1}" != $'\n' ]; do k=$((k + 1)); done ;; esac ;;
      '(') depth=$((depth + 1)) ;;
      ')') depth=$((depth - 1)); if [ "$depth" -eq 0 ]; then DQ_BODY=${s:$2:$((k - $2))}; DQ_END=$((k + 1)); return 0; fi ;;
    esac
    [ "$k" -lt "$n" ] && prev=${s:k:1}
    k=$((k + 1))
  done
  if [ "$kind" = tick ]; then DQ_BODY=$out; else DQ_BODY=${s:$2}; fi
  DQ_END=$n
}

# tokenize_all, $1 = command text: tokenize, then put each body tokenize cut out of a double-quoted
# word (TOK_SUBS) into TOKENS as commands of their own, right after the command that holds it, so
# the readers of the whole command (scan_whole_command, scan_env_names) read it like an unquoted
# $( ). check_command reads the bodies itself, through check_nested. A body's own bodies are put
# in the same way. TOK_GSEP, TOK_GCUT and TOK_TSEP follow the new places.
tokenize_all() {
  tokenize "$1"
  TOK_INSUB=" "
  [ "${#TOK_SUBS[@]}" -gt 0 ] || return 0
  local -a toks subs at out
  local gsep=$TOK_GSEP gcut=$TOK_GCUT tsep=$TOK_TSEP grp=$TOK_GROUP ngsep=" " ngcut=" " ntsep=" " ninsub=" " i n k=0 m g base
  toks=("${TOKENS[@]}"); subs=("${TOK_SUBS[@]}"); at=("${TOK_SUBAT[@]}")
  n=${#toks[@]}; m=${#subs[@]}; out=()
  for ((i = 0; i <= n; i++)); do
    if [ "$i" -lt "$n" ]; then
      out+=("${toks[$i]}")
      case "$gsep" in *" $i "*) ngsep+="$((${#out[@]} - 1)) " ;; esac
      case "$gcut" in *" $i "*) ngcut+="$((${#out[@]} - 1)) " ;; esac
      case "$tsep" in *" $i "*) ntsep+="$((${#out[@]} - 1)) " ;; esac
      [ "${toks[$i]}" = "$SEP" ] || continue
    else
      [ "$k" -lt "$m" ] || break
      out+=("$SEP")   # the last command may not end with a SEP
    fi
    while [ "$k" -lt "$m" ] && { [ "${at[$k]}" -le "$i" ] || [ "$i" -eq "$n" ]; }; do
      tokenize_all "${subs[$k]}"
      if [ "${#TOKENS[@]}" -gt 0 ]; then
        base=${#out[@]}
        for ((g = 0; g < ${#TOKENS[@]}; g++)); do ninsub+="$((base + g)) "; done   # session 43: words of a $( ) body
        for g in $TOK_GSEP; do ngsep+="$((base + g)) "; done
        for g in $TOK_GCUT; do ngcut+="$((base + g)) "; done
        for g in $TOK_TSEP; do ntsep+="$((base + g)) "; done
        [ "$TOK_GROUP" -eq 1 ] && grp=1
        out+=("${TOKENS[@]}" "$SEP")
      fi
      k=$((k + 1))
    done
  done
  TOKENS=("${out[@]}"); TOK_GSEP=$ngsep; TOK_GCUT=$ngcut; TOK_TSEP=$ntsep; TOK_GROUP=$grp; TOK_SUBS=(); TOK_SUBAT=(); TOK_INSUB=$ninsub
}

# Does the current command (W) run program $1? Wrappers such as sudo, env, time, npx and
# "pnpm exec" in front are allowed, and so are shell words such as then, do and {. On success TA
# holds the words after the program. Names are compared without regard to case, because macOS
# finds /opt/homebrew/bin/gh when a command says GH. PROG is left holding the program word.
# TA_VIA holds the first wrapper or option word passed on the way (empty when the program is the
# command itself, after shell words and VAR=value only): a wrapper such as xargs can add arguments.
ASSIGN_RE='^[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?='
is_assignment() { [[ $1 =~ $ASSIGN_RE ]]; }   # NAME=, NAME+= or NAME[i]=, as the shell reads one
# Shell words after which a command starts (if x; then gh ...). One list for tokenize and
# _tool_args (session 43, KIT-134 reuse note). _tool_args compares without regard to case.
is_shell_word() { case "$1" in if|then|else|elif|do|while|until|'!'|'{') return 0 ;; esac; return 1; }
tool_args() {
  local r
  shopt -s nocasematch
  _tool_args "$@"; r=$?
  shopt -u nocasematch
  return "$r"
}
_tool_args() {
  local want=$1 i=0 n=${#W[@]} w b wrap="" sfile=0 nw nb
  TA=(); PROG=""; TA_VIA=""; PROG_I=-1
  while [ "$i" -lt "$n" ]; do
    w=${W[$i]}
    b=${w##*/}; b=${b%%@*}
    PROG_I=$i   # the place in W of the program word, when one is found
    if [ -n "$b" ] && { [[ $b == "$want" ]] || { [ "$want" = claude ] && [[ $w == */claude/versions/* || $b == claude-code ]]; }; }; then
      TA=("${W[@]:$((i + 1))}"); PROG=$w   # claude also as its versioned binary or the claude-code package
      return 0
    fi
    # A wrapper is known by its last path part too: /usr/bin/env gh is env gh (review 13).
    # macOS also ships /usr/bin/command, builtin and exec as scripts that run the builtin (review 14).
    case "$w" in */*) case "${w##*/}" in sudo|doas|env|nohup|nice|timeout|stdbuf|xargs|caffeinate|watch|time|arch|script|command|builtin|exec) w=${w##*/} ;; esac ;; esac
    # script's log file, whatever it looks like (1.log, 2024.txt), is not the program (QA review 15 B-2).
    if [ "$sfile" -eq 1 ]; then case "$w" in -*) ;; *) sfile=0; i=$((i + 1)); continue ;; esac; fi
    if is_shell_word "$w"; then i=$((i + 1)); continue; fi   # shell words: the command follows them
    # A direct command -v/-V describes an executable. A wrapper can supply or change its words.
    if [ -z "$wrap" ]; then
      case "$w:${W[$((i + 1))]-}" in command:-v|command:-V) PROG=${W[$i]}; return 1 ;; esac
    fi
    case "$w" in
      [A-Za-z_]*=*)
        # VAR=value in front, only when VAR is a name the shell takes as one (review 12: in
        # opt/homebrew/bin/g[h=] the part before = is no name, so it is the program word).
        if is_assignment "$w"; then i=$((i + 1)); else PROG=${W[$i]}; return 1; fi ;;
      # coproc (bash, zsh), repeat N (zsh), arch and script also run the command after them (review 13).
      sudo|doas|env|command|builtin|exec|time|nohup|nice|timeout|noglob|nocorrect|stdbuf|npx|bunx|pnpx|npm|pnpm|yarn|bun|dlx|x|run|run-script|xargs|caffeinate|watch|coproc|arch|script)
        wrap=$w; [ -n "$TA_VIA" ] || TA_VIA=$w; i=$((i + 1))
        [ "$w" = script ] && sfile=1 ;;   # script [options] file command: the first word is its log file
      repeat)
        wrap=$w; [ -n "$TA_VIA" ] || TA_VIA=$w; i=$((i + 2)) ;;   # repeat <count> command, whatever the count
      -*)
        [ -n "$TA_VIA" ] || TA_VIA=$w
        case "$wrap:$w" in   # options that take a value, so the value is not mistaken for the program
          sudo:-[ugpCrtUDT]|doas:-[uC]|env:-[uCSP]|env:--unset|env:--chdir|env:--split-string|exec:-a|nice:-n|timeout:-[ks]|timeout:--signal|timeout:--kill-after|time:-[of]|arch:-arch|arch:-d|script:-[tT]|npx:-p|npx:-c|npx:--package|npx:--call|pnpm:-F|pnpm:--filter|npm:-w|npm:--workspace|npm:--prefix|yarn:--cwd|bun:--cwd|xargs:-[IJLnPsEdRS]|caffeinate:-[tw]|watch:-n)
            i=$((i + 2)) ;;
          npm:--*=*|pnpm:--*=*) i=$((i + 1)) ;;
          sudo:-R|sudo:--chdir|sudo:--user|sudo:--group|sudo:--other-user|sudo:--prompt|sudo:--close-from|sudo:--chroot|sudo:--role|sudo:--type|sudo:--host|sudo:--command-timeout|pnpm:-C|pnpm:--dir|npm:-C|npm:--loglevel|npm:--*|pnpm:--*)
            # Review 15: more options that take a value: sudo's long ones, pnpm -C and --dir, npm -C
            # and --loglevel, and any other --name value pair of npm or pnpm before its command word.
            # The next word is taken as the value unless it is the program looked for, or, for a
            # pair the guard does not know, a wrapper or shell word, so nothing main read is lost.
            # A word that is not plain ($X, a glob) is never taken as a value: npm reads an unknown
            # --name as a switch, and the shell may split the word, so it stays the program word,
            # which the program-name rule refuses as main did (security review 15).
            i=$((i + 1)); nw=${W[$i]-}; nb=${nw##*/}; nb=${nb%%@*}
            case "$nw" in ""|-*) ;; *)
              if plain_word "$nw" "@+:" && ! { [[ $nb == "$want" ]] || { [ "$want" = claude ] && [[ $nw == */claude/versions/* || $nb == claude-code ]]; }; }; then
                case "$w:$nb" in
                  --loglevel:*|--dir:*|-C:*|--chdir:*|--user:*|--group:*|--other-user:*|--prompt:*|--close-from:*|--chroot:*|--role:*|--type:*|--host:*|--command-timeout:*|-R:*) i=$((i + 1)) ;;
                  *:if|*:then|*:else|*:elif|*:do|*:while|*:until|*:'!'|*:'{'|*:repeat|*:sudo|*:doas|*:env|*:command|*:builtin|*:exec|*:time|*:nohup|*:nice|*:timeout|*:noglob|*:nocorrect|*:stdbuf|*:npx|*:bunx|*:pnpx|*:npm|*:pnpm|*:yarn|*:bun|*:dlx|*:x|*:run|*:run-script|*:xargs|*:caffeinate|*:watch|*:coproc|*:arch|*:script) ;;
                  *) i=$((i + 1)) ;;
                esac
              fi ;;
            esac ;;
          *) i=$((i + 1)) ;;
        esac ;;
      [0-9]*)
        case "$w" in
          *[!0-9.smhd]*) PROG=$w; return 1 ;;
          *) [ -n "$TA_VIA" ] || TA_VIA=$w; i=$((i + 1)) ;;   # a duration for timeout or nice
        esac ;;
      *)
        # coproc NAME { ...; }: the word before the { is the coprocess's name, not a program.
        if [ "$wrap" = coproc ] && [ "${W[$((i + 1))]-}" = "{" ]; then i=$((i + 1)); continue; fi
        PROG=$w; return 1 ;;
    esac
  done
  PROG_I=-1
  return 1
}

# Review 11: the guard reads a program word, and gh's, git's and orca's command words, only when
# they are plain: after tokenize has removed quotes and decoded $'...', only letters, digits and
# _ . / -, optionally after a leading ~/ (plain_word). Any other sign may be one the shell changes
# after the guard reads it: $ and backticks, globs (* ? [ ]), braces, zsh's =name, ~name, and its
# extended globs (# ^ ~ <->), and a glob group, which tokenize cuts at '(' (W_GROUP). A program
# word may also hold @ (npx's package@version), + (g++) and : (':' itself, npm run db:migrate):
# none of them changes a word without a '(', which is cut and refused on its own.
plain_word() {   # $1 = word, $2 = extra signs allowed (here only "@+:")
  local w=$1
  case "$w" in '~/'*) w=${w#'~/'} ;; esac
  [ -n "$w" ] || return 1
  case "$2" in
    "@+:") case "$w" in *[!A-Za-z0-9_./@+:-]*) return 1 ;; esac ;;
    *) case "$w" in *[!A-Za-z0-9_./-]*) return 1 ;; esac ;;
  esac
  return 0
}
# expands_later: 0 when a word that is not a command word holds a sign the shell may expand after
# the guard reads it: $ or a backtick, a glob or brace sign, zsh's number glob <->, a leading =
# (zsh's =name), or zsh's # ^ ~ (extended globs, ~name). Used where values can hold spaces and
# other text, so an allow-list would refuse ordinary values. A word with a / in it, owner/repo#5,
# keeps that / whatever # or ^ make of it, so it cannot become a command word or an id. A ~ does
# not: zsh's x~y keeps what matches x and drops what matches y, / included, so run-use~x/y can
# pass run-use. So a ~ counts anywhere except a leading ~/ (review 13).
expands_later() {
  local w=$1
  case "$w" in
    *['$`*?[{}<']*|=*) return 0 ;;
  esac
  case "$w" in '~/'*) w=${w#'~/'} ;; esac
  case "$w" in
    *'~'*) return 0 ;;
    */*) return 1 ;;
    *['#^']*) return 0 ;;
  esac
  return 1
}
PLAIN_FIX="Instead: write the program and its command words out plainly (letters, digits, _ . / and -), for example gh pr view 5 or orca terminal list."

# Split flags from positional words. $1 = space-separated flags that take a value, written
# with spaces around each (" -R --repo "). The rest are the words to read.
# Fills GP (positional words), GFLAGS (flags seen, value-taking ones too, space-separated) and GV_* (values we use).
set_gv() {
  case "$1" in
    -R|--repo) GV_REPO=$2 ;;
    -B|--base) GV_BASE=$2 ;;
    --branch) GV_BRANCH=$2 ;;
    --target) GV_TARGET=$2 ;;
    -X|--request|--method) GV_METHOD=$2 ;;
    --match-head-commit) GV_MATCH=$2 ;;
  esac
}
parse_args() {
  local vf=$1 w v name rest ch
  shift
  GP=(); GFLAGS=" "; GV_REPO=""; GV_BASE=""; GV_BRANCH=""; GV_TARGET=""; GV_METHOD=""; GV_MATCH=""
  while [ $# -gt 0 ]; do
    w=$1; shift
    case "$w" in
      --*=*) name=${w%%=*}; v=${w#*=}; GFLAGS+="$name "; set_gv "$name" "$v" ;;
      --*)
        GFLAGS+="$w "
        case "$vf" in
          *" $w "*) v=${1-}; if [ $# -gt 0 ]; then shift; fi; set_gv "$w" "$v" ;;
        esac ;;
      -?*)
        rest=${w#-}
        while [ -n "$rest" ]; do
          ch=${rest:0:1}; rest=${rest:1}
          case "$vf" in
            *" -$ch "*)
              if [ -n "$rest" ]; then v=$rest; rest=""; else v=${1-}; if [ $# -gt 0 ]; then shift; fi; fi
              GFLAGS+="-$ch "; set_gv "-$ch" "$v" ;;
            *) GFLAGS+="-$ch " ;;
          esac
        done ;;
      *) GP+=("$w") ;;
    esac
  done
}
has_flag() { case "$GFLAGS" in *" $1 "*) return 0 ;; esac; return 1; }

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
is_protected_branch() { [ "$1" = main ] || [ "$1" = prod ]; }

# ---------------------------------------------------------------- where is the command running

# Follow "cd <dir>" so a later git command is looked at in the right folder.
track_cd() {
  local t new
  if ! { tool_args cd || tool_args pushd; }; then
    { tool_args popd || tool_args chdir; } && FOLDER_MOVED=1
    return 0
  fi
  # Review 15 (security note 2): any cd the guard reads, at any depth, also one a nested body
  # spells so the scan of the whole command misses it (c\d), moves the folder. Round 6: except the
  # one plain cd scan_whole_command found (plain_cd_at), read here at the top level.
  if ! { [ "$DEPTH" -eq 0 ] && [ "$PLAIN_CD_N" -eq 1 ] && [ "${#TA[@]}" -eq 1 ] && [ "${TA[0]}" = "$PLAIN_CD_WORD" ]; }; then
    FOLDER_MOVED=1
  fi
  t=""
  local w
  for w in "${TA[@]}"; do case "$w" in -*) ;; *) t=$w; break ;; esac; done
  [ -n "$t" ] || t=$HOME
  case "$t" in
    -|*'$'*|*'`'*) CURDIR_OK=0; return 0 ;;
    "~") t=$HOME ;;
    "~/"*) t=$HOME/${t#"~/"} ;;
  esac
  case "$t" in /*) ;; *) t=$CURDIR/$t ;; esac
  if new=$(cd "$t" 2>/dev/null && pwd -P); then
    if [ "${t#/}" != "$t" ] && [ -n "$new" ]; then CURDIR=$new; CURDIR_OK=1; fi
    BRANCH_NOW=""
  else
    CURDIR_OK=0
  fi
}

# Follow "git checkout <branch>" and "git switch <branch>" earlier in the same command, so
# "git checkout feature && git merge origin/main" is judged on feature, not on where the repo is now.
track_checkout() {
  tool_args git || return 0
  git_parse
  case "$GSUB" in checkout|switch) ;; *) return 0 ;; esac
  [ "${#GC[@]}" -eq 0 ] && [ "$CURDIR_OK" -eq 1 ] || { BRANCH_NOW="?"; return 0; }
  local a new="" next_is_new=0 created=0
  for a in "${GARGS[@]}"; do
    if [ "$next_is_new" -eq 1 ]; then new=$a; created=1; next_is_new=0; continue; fi
    case "$a" in
      --) break ;;
      -b|-B|-c|-C|--orphan) next_is_new=1 ;;
      -) new="-" ;;
      -*) ;;
      *) [ -z "$new" ] && new=$a ;;
    esac
  done
  [ -n "$new" ] || return 0
  if [ "$new" = "-" ]; then BRANCH_NOW="?"
  elif [ "$created" -eq 1 ] || git -C "$CURDIR" show-ref --verify --quiet "refs/heads/$new" 2>/dev/null; then BRANCH_NOW=$new
  elif git -C "$CURDIR" rev-parse --verify --quiet "$new^{commit}" >/dev/null 2>&1; then BRANCH_NOW="?"   # a tag or commit: detached
  fi   # otherwise it was a file path: the branch has not changed
  return 0
}

# Work out the branch a git command would act on. $@ = the -C folders given to git.
# BRANCH = the branch name. BSTATE = ok (branch known), detached (a folder we could read, but
# no branch), or unknown (we could not tell which folder). RDIR = that folder, when known.
resolve_branch() {
  BRANCH=""; BSTATE=unknown; RDIR=""
  if [ -n "$BRANCH_NOW" ] && [ "$#" -eq 0 ]; then   # an earlier checkout in this command moved us
    if [ "$BRANCH_NOW" = "?" ]; then BSTATE=detached; else BRANCH=$BRANCH_NOW; BSTATE=ok; fi
    [ "$CURDIR_OK" -eq 1 ] && RDIR=$CURDIR
    return 0
  fi
  local d=$CURDIR ok=$CURDIR_OK c
  for c in "$@"; do
    case "$c" in *'$'*|*'`'*) ok=0 ;; esac
    case "$c" in /*) d=$c; ok=1 ;; *) d=$d/$c ;; esac
  done
  [ "$ok" -eq 1 ] || return 0
  d=$(cd "$d" 2>/dev/null && pwd -P) || return 0
  RDIR=$d
  BSTATE=detached
  BRANCH=$(git -C "$d" symbolic-ref --short -q HEAD 2>/dev/null) || BRANCH=""
  [ -n "$BRANCH" ] && BSTATE=ok
  return 0
}

# Read git's own options and find the subcommand. Needs TA (the words after "git").
# Fills GSUB (push, merge ...), GARGS (the words after it) and GC (the -C folders).
git_parse() {
  GSUB=""; GARGS=(); GC=()
  local i=0 n=${#TA[@]} w
  while [ "$i" -lt "$n" ]; do
    w=${TA[$i]}
    case "$w" in
      -C) GC+=("${TA[$((i + 1))]-}"); i=$((i + 2)) ;;
      -c|--namespace) i=$((i + 2)) ;;
      --git-dir|--work-tree) GC+=('$odd'); i=$((i + 2)) ;;   # another repo: say "unknown"
      --git-dir=*|--work-tree=*) GC+=('$odd'); i=$((i + 1)) ;;
      -*) i=$((i + 1)) ;;
      *) GSUB=$w; GARGS=("${TA[@]:$((i + 1))}"); return 0 ;;
    esac
  done
}

# Run gh in the folder the command runs in.
gh_run() { ( if [ "$CURDIR_OK" -eq 1 ]; then cd "$CURDIR" 2>/dev/null; fi; gh "$@" ); }

# ---------------------------------------------------------------- is this session an Orca worker

# Find the orca command. ORCA_CLI_BIN_DIR comes first: Orca sets it in the session's environment,
# which no command can change. PATH comes second, because it holds folders an agent can write to,
# such as /opt/homebrew/bin, where a fake orca could be put.
find_orca() {
  ORCA_BIN=""
  if [ -n "${ORCA_CLI_BIN_DIR:-}" ] && [ -x "$ORCA_CLI_BIN_DIR/orca" ]; then
    ORCA_BIN=$ORCA_CLI_BIN_DIR/orca
  else
    ORCA_BIN=$(command -v orca 2>/dev/null) || ORCA_BIN=""
  fi
  [ -n "$ORCA_BIN" ]
}

# Sets WORKER_STATE, asking Orca at most once per run of the guard:
#   no      - no ORCA_TERMINAL_HANDLE (not started by Orca), or Orca lists no worker on it that is not released
#   yes     - the handle is the terminal of a supervised worker that is not released
#   unknown - the handle is set, but Orca could not be asked, its answer could not be read, or
#             the list had more pages than the guard reads and the handle was not on those it read
worker_state() {
  [ -n "$WORKER_STATE" ] && return 0
  local handle=${ORCA_TERMINAL_HANDLE:-}
  if [ -z "$handle" ]; then WORKER_STATE=no; return 0; fi
  worker_lookup "$handle"
  WORKER_STATE=$LOOKUP_STATE; MY_DISPATCHES=$LOOKUP_IDS
}
# worker_lookup <handle>: sets LOOKUP_STATE (yes, no or unknown, as above) and LOOKUP_IDS for any
# terminal handle. Only worker_state calls it today, for this session's own handle; it is kept
# apart so a later check can ask about another terminal the same way.
worker_lookup() {
  local handle=$1 out ans kind ids cursor="" page=0 us=$'\x1f'
  local -a args
  LOOKUP_STATE=unknown; LOOKUP_IDS=" "
  if ! find_orca; then return 0; fi
  while [ "$page" -lt 20 ]; do
    page=$((page + 1))
    args=(orchestration worker-list --environment local --json --limit 100)
    [ -n "$cursor" ] && args+=(--cursor "$cursor")
    if ! out=$("$ORCA_BIN" "${args[@]}" 2>/dev/null); then return 0; fi
    ans=$("$JQ" -r --arg h "$handle" --arg us "$us" '
      if type == "object" and .ok == true and (.result.workers | type) == "array" then
        [.result.workers[] | select(type == "object" and .terminal == $h and .terminalState != "released") | ((.dispatchId // "") | tostring)] as $m
        | (if ($m | length) > 0 then "yes" else "no" end) + $us + ($m | join(" ")) + $us + ((.result.nextCursor // "") | tostring)
      else "bad" end' <<<"$out" 2>/dev/null) || ans=bad
    IFS=$us read -r kind ids cursor <<<"$ans"
    case "$kind" in
      yes) LOOKUP_STATE=yes; LOOKUP_IDS=" $ids "; return 0 ;;
      no) if [ -z "$cursor" ]; then LOOKUP_STATE=no; return 0; fi ;;
      *) return 0 ;;
    esac
  done
  # more pages than the guard reads, and the handle was not on them: LOOKUP_STATE stays unknown
}

# Sets COORD_STATE, asking Orca at most once per run of the guard:
#   yes     - 'orca orchestration run-current --from <handle>' reports a run: this terminal is bound as its coordinator.
#             For a trusted bot (decision 110), which has no handle, 'run-current' with no --from: Orca
#             resolves the caller from the bot's own session and refuses a --from that names another
#             ('consumer_fenced', Orca's cli/orchestration/identity/session-caller-flags.js).
#   no      - no handle and not a trusted bot, or Orca reports no run for this caller
#   unknown - Orca could not be asked, or its answer could not be read
coordinator_state() {
  [ -n "$COORD_STATE" ] && return 0
  local handle=${ORCA_TERMINAL_HANDLE:-} out ans
  local -a who=(--from "$handle")
  if [ -z "$handle" ]; then
    is_trusted_bot || { COORD_STATE=no; return 0; }
    who=()
  fi
  if ! find_orca; then COORD_STATE=unknown; return 0; fi
  if ! out=$("$ORCA_BIN" orchestration run-current "${who[@]}" --environment local --json 2>/dev/null </dev/null); then COORD_STATE=unknown; return 0; fi
  ans=$("$JQ" -r '
    if type == "object" and .ok == true and (.result | type) == "object" then
      (if (.result.runId | type) == "string" and (.result.runId | length) > 0 then "yes " + .result.runId
       elif .result.runId == null then "no" else "bad" end)
    else "bad" end' <<<"$out" 2>/dev/null) || ans=bad
  case "$ans" in
    "yes "*) COORD_STATE=yes; COORD_RUN=${ans#yes } ;;
    no) COORD_STATE=no ;;
    *) COORD_STATE=unknown ;;
  esac
}

# Decision 110: a bot the owner trusts does what the owner does in the loop. Sets BOT_STATE (yes or
# no) and BOT_NAME, asking at most once per run of the guard. yes only when all of these hold:
#  - no ORCA_TERMINAL_HANDLE: a supervised worker keeps its minted handle, a chat or bot has none;
#  - the profile's trustedBots (read through the profile reader, which only the owner's file feeds)
#    names at least one bot; an empty list asks Orca nothing;
#  - ORCA_AGENT_SESSION_ID is set and plain, and Orca's worker list shows no worker that is not
#    released on this session's address, orca_session_id:<id> (Orca's
#    shared/agent-session/lifecycle/launch/agent-session-caller-env.js names a chat caller so);
#  - 'orca bot list --json', asked with this session's own environment, answers ok with exactly one
#    entry marked "self": true, and that entry's name is in trustedBots.
# The name comes only from Orca's "self" entry, never from a variable, an argument or the command.
# Any failure to read the profile, ask Orca or read its answer is "no".
BOT_STATE=""; BOT_NAME=""
BOT_NAME_RE='^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$'   # the profile reader's BOT_NAME_RE is its twin
SESSION_ID_RE='^[A-Za-z0-9_-][A-Za-z0-9_.-]{0,199}$'
trusted_bot_state() {
  [ -n "$BOT_STATE" ] && return 0
  BOT_STATE=no; BOT_NAME=""
  [ -z "${ORCA_TERMINAL_HANDLE:-}" ] || return 0
  local sid=${ORCA_AGENT_SESSION_ID:-} f="${ZEROE_AGENTIC_DIR:-${HOME:-}/.zeroe-agentic}/profile.json"
  local reader="${BASH_SOURCE[0]%/*}/../skills/coordinate/2026-12-11-profile.py" list="" out name
  [[ $sid =~ $SESSION_ID_RE ]] || return 0
  { [ -f "$f" ] && [ -r "$f" ] && [ -f "$reader" ] && [ -x /usr/bin/python3 ]; } || return 0
  list=$(/usr/bin/python3 -I "$reader" get trustedBots 2>/dev/null </dev/null) || return 0
  "$JQ" -e 'type == "array" and length > 0' >/dev/null 2>&1 <<<"$list" || return 0
  find_orca || return 0
  out=$("$ORCA_BIN" bot list --json 2>/dev/null </dev/null) || return 0
  name=$("$JQ" -r '
    if type == "object" and .ok == true and (.result | type) == "object" and (.result.bots | type) == "array" then
      [.result.bots[] | select(type == "object" and .self == true)] as $s
      | if ($s | length) == 1 and ($s[0].name | type) == "string" then $s[0].name else "" end
    else "" end' <<<"$out" 2>/dev/null) || return 0
  [[ $name =~ $BOT_NAME_RE ]] || return 0
  "$JQ" -e --arg n "$name" 'any(.[]; . == $n)' >/dev/null 2>&1 <<<"$list" || return 0
  worker_lookup "orca_session_id:$sid"
  [ "$LOOKUP_STATE" = no ] || return 0
  BOT_STATE=yes; BOT_NAME=$name
}
is_trusted_bot() { trusted_bot_state; [ "$BOT_STATE" = yes ]; }

# The list of who is allowed (decision 36). $1 = the rule, $2 = what the command would do.
# Returns 0 only for the coordinator's session: the handle is set, Orca reports a run bound to it
# as its coordinator, and Orca's worker list does not show it as a worker that is not released; or
# a trusted bot (decision 110) that Orca reports bound to a run. Anything else, and any failure to
# ask Orca, refuses.
refuse_unless_coordinator() {
  local rule=$1 what=$2 h=${ORCA_TERMINAL_HANDLE:-}
  local only="Only the coordinator's session can do this: a terminal Orca reports as bound to a run as its coordinator, and not a worker. A person, {owner}, can always merge or comment on GitHub by hand."
  # Session 43 (KIT-134 reuse note): is_coordinator holds the order of the checks; this only
  # picks the reason from the states it left.
  is_coordinator && return 0
  if [ -z "$h" ] && [ "$BOT_STATE" = yes ]; then
    refuse "$rule Orca does not report this bot bound as the run's coordinator. Instead: ask the bound coordinator to do this or ask the owner to bind the intended coordinator."
    return 1
  fi
  if [ -z "$h" ]; then
    refuse "$rule This session has no Orca terminal handle, so the guard cannot tell it is the coordinator, and it refuses to $what. $only Instead: run it from the coordinator's Orca session, or leave it for {owner}."
    return 1
  fi
  case "$WORKER_STATE" in
    no) ;;
    yes)
      refuse "$rule This session runs in an Orca terminal, a supervised worker, and the command would $what. $only Instead: stop at your open pull request and put your report in its description. The coordinator reviews it and merges it."
      return 1 ;;
    *)
      refuse "$rule This session has an Orca terminal handle, but the guard could not ask Orca whether it is a worker (Orca not running, an answer it could not read, or a list too long to read), so it refuses to $what. $only Instead: check that Orca is running ('orca orchestration worker-list --environment local --json'), then try again."
      return 1 ;;
  esac
  case "$COORD_STATE" in
    no)
      refuse "$rule Orca reports no run bound to this terminal as its coordinator, so the guard refuses to $what. $only Instead: run it from the coordinator's session, or leave it for {owner}." ;;
    *)
      refuse "$rule The guard could not ask Orca whether this terminal is a run's coordinator (Orca not running, or an answer it could not read), so it refuses to $what. $only Instead: check that Orca is running ('orca orchestration run-current --environment local --json'), then try again." ;;
  esac
  return 1
}
MERGE_RULE="Rule: only the coordinator merges into main or posts a pull request or issue comment or review (decisions 23 and 36)."

# KIT-511: a run's coordinator merges and comments only on its own run's repo. Without this, run A's
# coordinator could post the PASS line that opens run B's merge (legacy fixture, see decision 116 for current routing).
# The run's repo is .repo in ${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/coordinator/<run>/state.json,
# which round-state.py writes. It is read with jq only, and a linked folder or file is refused, as
# the Ledger's script refuses a linked .ledger. Call after is_coordinator (COORD_RUN is set).
# $1 = the pull request's owner/name ("" when the guard could not read it), $2 = what the command would do.
RUN_REPO_FIX="Instead: run it from the coordinator of the run whose repo it is, in that run's own session."
own_run_repo() {
  local want=$1 what=$2 d f have="" pre="Rule: a run's coordinator merges and posts comments only on its own run's repo (KIT-511)."
  d="${ZEROE_AGENTIC_DIR:-${HOME:-}/.zeroe-agentic}/coordinator"
  f="$d/$COORD_RUN/state.json"
  if ! [[ $COORD_RUN =~ ^[A-Za-z0-9_-]{1,80}$ ]]; then
    refuse "$pre Orca did not report a plain run id, so the guard refuses to $what. $RUN_REPO_FIX"
    return 1
  fi
  if [ -L "$d" ] || [ -L "$d/$COORD_RUN" ] || [ -L "$f" ]; then
    refuse "$pre The run state file or a parent folder is a link, so the guard does not read it and refuses to $what. $RUN_REPO_FIX"
    return 1
  fi
  if [ -f "$f" ] && [ -r "$f" ]; then
    have=$("$JQ" -r -s 'if length == 1 and (.[0] | type) == "object" and (.[0].repo | type) == "string" then .[0].repo else "" end' "$f" 2>/dev/null </dev/null) || have=""
  fi
  if ! [[ $have =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
    refuse "$pre The run has no readable state with its repo, so the guard cannot tell which repo this run is for, and it refuses to $what. $RUN_REPO_FIX"
    return 1
  fi
  if [ -z "$want" ]; then
    refuse "$pre This session is the coordinator of this run, and the guard cannot tell which repo the command would $what on${REPO_WHY:+ ($REPO_WHY)}, so it refuses. Instead: name the repo, as -R <owner>/<repo> or a full https://github.com/<owner>/<repo>/pull/<number> address, or repos/<owner>/<repo>/... in an API call."
    return 1
  fi
  if [ "$(lower "$want")" != "$(lower "$have")" ]; then
    refuse "$pre This session is the coordinator of a different repo from the one the command would $what on. $RUN_REPO_FIX"
    return 1
  fi
  return 0
}

# The owner/name a comment command names, in REPO_OUT: "" when the guard cannot read it, with
# REPO_WHY saying why.
REPO_OUT=""; REPO_WHY=""
repo_named() {   # $1 = a -R value, a github.com address, or owner/name
  local v=$1 h
  REPO_OUT=""
  case "$v" in *://*) v=${v#*://} ;; esac
  v=${v#git@}
  h=${v%%[/:]*}
  if [ "$h" != "$v" ] && [ "$(lower "$h")" = github.com ]; then v=${v#*[/:]}; fi
  v=${v%/}; v=${v%.git}
  if [[ $v =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then REPO_OUT=$v; else REPO_WHY="the repo argument is not owner/name on github.com"; fi
}
repo_of_folder() {   # gh's own choice when no -R: the folder's origin. GH_REPO would change it.
  local url
  REPO_OUT=""
  if [ -n "${GH_REPO:-}" ] || cmd_has '(^|[^A-Za-z0-9_])GH_REPO\+?='; then REPO_WHY="GH_REPO is set"; return 0; fi
  if [ "$CURDIR_OK" -ne 1 ]; then REPO_WHY="the folder the command runs in is not known"; return 0; fi
  url=$(git -C "$CURDIR" remote get-url origin 2>/dev/null </dev/null) || url=""
  case "$url" in
    https://github.com/*|git@github.com:*|ssh://git@github.com/*) repo_named "$url" ;;
    *) REPO_WHY="the folder's origin is not a github.com repo" ;;
  esac
}

# Does this gh api or curl call write? Needs GV_METHOD and GFLAGS from parse_args.
gh_api_writes() {
  local m
  m=$(printf '%s' "$GV_METHOD" | tr '[:lower:]' '[:upper:]')
  case "$m" in
    PUT|POST|PATCH|DELETE|*'$'*|*'`'*) return 0 ;;   # a method the guard cannot read counts as a write (security review 10)
    "") if has_flag -f || has_flag -F || has_flag --field || has_flag --raw-field || has_flag --input; then return 0; fi ;;   # fields make gh send a POST
    *) if has_flag --input; then return 0; fi ;;
  esac
  return 1
}
curl_writes() {
  local m w write=0
  m=$(printf '%s' "$GV_METHOD" | tr '[:lower:]' '[:upper:]')
  case "$m" in
    PUT|POST|PATCH|DELETE|*'$'*|*'`'*) write=1 ;;
    "")
      for w in -d --data --data-raw --data-binary --data-ascii --data-urlencode --json -F --form -T --upload-file; do
        has_flag "$w" && write=1
      done
      has_flag -G && write=0
      has_flag --get && write=0 ;;
  esac
  [ "$write" -eq 1 ]
}
CURL_VALUE_FLAGS=" -X --request -d --data --data-raw --data-binary --data-ascii --data-urlencode --json -F --form -T --upload-file -H --header -o --output -u --user -A --user-agent -e --referer -b --cookie -c --cookie-jar -m --max-time -w --write-out -x --proxy -K --config --url-query "
GH_API_VALUE_FLAGS=" -R --repo -X --method -f --raw-field -F --field -H --header --input -q --jq -t --template --hostname --cache -p --preview "

# GraphQL mutations that add, change, hide or delete a comment or a review.
COMMENT_MUTATIONS='(addComment|addPullRequestReview[A-Za-z]*|submitPullRequestReview|updateIssueComment|updatePullRequestReview[A-Za-z]*|deleteIssueComment|deletePullRequestReview[A-Za-z]*|minimizeComment|unminimizeComment)([^A-Za-z0-9_]|$)'
# REST endpoints for comments and reviews, such as repos/o/r/issues/5/comments or repos/o/r/pulls/5/reviews.
COMMENT_ENDPOINT='(^|/)(repos/[^/]+/[^/]+|repositories/[0-9]+)/(.*/)?(comments|reviews)([/?#]|$)'

# ---------------------------------------------------------------- the rules
# One function per rule. Each returns 0 to allow, or calls refuse and returns 1.

# Decisions 21 and 23: never push to main or prod.
rule_push_to_protected_branch() {
  tool_args git || return 0
  git_parse
  [ "$GSUB" = push ] || return 0
  local a skip=0 repo_flag=0 pos refs r dst
  pos=(); refs=()
  for a in "${GARGS[@]}"; do
    if [ "$skip" -eq 1 ]; then skip=0; continue; fi
    case "$a" in
      --all|--branches|--mirror)
        refuse "Rule: never push to main or prod (decisions 21 and 23). This option pushes every branch, main and prod included. Instead: push your own branch by name, git push -u origin <branch>, and open a pull request."
        return 1 ;;
      --repo) repo_flag=1; skip=1 ;;
      --repo=*) repo_flag=1 ;;
      -o|--push-option|--receive-pack|--exec) skip=1 ;;
      -*) ;;
      *) pos+=("$a") ;;
    esac
  done
  if [ "$repo_flag" -eq 1 ]; then refs=("${pos[@]}"); else refs=("${pos[@]:1}"); fi

  if [ "${#refs[@]}" -eq 0 ]; then   # no branch named: git pushes the current branch
    resolve_branch "${GC[@]}"
    if is_protected_branch "$BRANCH"; then
      refuse "Rule: never push to main or prod (decisions 21 and 23). You are on a protected branch, and a push with no branch named pushes it. Instead: switch to a feature branch, push it by name, git push -u origin <branch>, and open a pull request."
      return 1
    fi
    if [ "$BSTATE" != ok ]; then
      refuse "Rule: never push to main or prod (decisions 21 and 23). The guard cannot tell which branch this push would send, so it refuses. Instead: name the branch, git push origin <branch>."
      return 1
    fi
    return 0
  fi

  for r in "${refs[@]}"; do
    r=${r#+}
    case "$r" in *:*) dst=${r#*:} ;; *) dst=$r ;; esac
    case "$dst" in
      *'$'*|*'`'*)
        refuse "Rule: never push to main or prod (decisions 21 and 23). The guard cannot read the push destination, because it holds a variable or a command. Instead: write the branch name out, git push origin <branch>."
        return 1 ;;
      *'*'*)
        refuse "Rule: never push to main or prod (decisions 21 and 23). The refspec is a pattern that could reach main or prod. Instead: push one branch by name, git push origin <branch>."
        return 1 ;;
      # Session 43, security review 3 (B3): zsh reads main<1-2> as a number glob, bash as main and
      # a redirection, so a target holding < or > is one the guard cannot place.
      *'<'*|*'>'*)
        refuse "Rule: never push to main or prod (decisions 21 and 23). The guard cannot read the push destination, because the shell may read its < or > as a redirection. Instead: write the branch name out, git push origin <branch>."
        return 1 ;;
    esac
    dst=${dst#refs/heads/}
    if [ "$dst" = HEAD ] || [ "$dst" = "@" ]; then
      resolve_branch "${GC[@]}"
      if is_protected_branch "$BRANCH"; then
        refuse "Rule: never push to main or prod (decisions 21 and 23). This refspec would push a protected branch. Instead: switch to a feature branch, push it by name, git push -u origin <branch>, and open a pull request."
        return 1
      fi
      if [ "$BSTATE" != ok ]; then
        refuse "Rule: never push to main or prod (decisions 21 and 23). The guard cannot tell which branch the refspec names. Instead: name the branch, git push origin <branch>."
        return 1
      fi
    elif is_protected_branch "$dst"; then
      refuse "Rule: never push to main or prod (decisions 21 and 23). The refspec targets a protected branch (this includes deleting it). Instead: push a feature branch, git push -u origin <branch>, and open a pull request. The coordinator merges into main; a person releases to prod."
      return 1
    fi
  done
  return 0
}

# KIT-253 (wave 0 gap W0-13): the loop cleans up without force. In a loop session (Orca shows it
# as a worker that is not released, or as a run's bound coordinator; a round counts once it has
# bound itself) the guard refuses a forced delete of a branch or a workspace: 'git branch -D',
# '--delete --force', '-d -f' and their combined forms ('-df', '--del --forc'); 'git worktree
# remove --force' or '-f' (once or twice, '-ff'); and 'orca worktree rm --force' (rm, remove or
# delete). git's -C and -c in front are read as usual. A word the guard cannot read ($X, a
# backtick, a pattern) in such a command could be the force flag, so in the loop it counts as one.
# KIT-256 adds the other forms of the same loss: any forced 'git branch' ('-f', '--force', '-M',
# '-C': a reset, move or copy over an existing branch); 'git update-ref' deleting or setting a
# branch ref (refs/heads/..., HEAD or @, in any case) or reading --stdin; a git alias set on the same
# line with '-c alias.<x>=...' (followed up to 10 steps; one the guard cannot read is refused); and
# 'orca worktree rm --allow-failed-archive-hook' or '-f'. It also narrows the unreadable-word test:
# in 'git branch' such a word is refused only in an option position (before '--', and not the
# quoted value of an option that takes one, such as --contains "$SHA"), or when the command is a
# delete. 'git worktree remove', 'orca worktree rm' and 'git update-ref' still refuse any.
# KIT-301 adds: 'git checkout -B' and 'git switch -C' ('--force-create', bundles, abbreviations),
# which reset a branch that exists (the trial exception judges only the branch reset); a 'git
# config' write of an alias.<x> whose value the force rule refuses when the same alias is set
# with -c on the line, or whose value or key it cannot read (reads, unsets and edits stay
# allowed); and git config set through GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS, GIT_CONFIG_KEY_<n>
# or GIT_CONFIG_VALUE_<n> on a line with a git command (rule_git_config_env). 'git branch --list
# "$P"' (or -l) takes a quoted unreadable pattern, as the value-taking options do.
# KIT-471 adds 'git worktree add -B' (bundled, or joined to its name), which resets a branch as
# checkout -B does, with the same trial exception; and GIT_CONFIG_* set in a nested body (bash -c,
# eval) after the git command ran.
# One exception, for the coordinator's own scratch trial merges, and only for the coordinator,
# with no wrapper or alias in front: a forced 'git branch' when every branch named is a plain name
# that starts trial-, and a forced worktree remove when the folder is an absolute path whose real
# folder (links followed) is under /private/tmp/ (this Mac's scratchpads are there) or under /tmp/
# where /tmp is a real folder (Linux); for orca, only with exactly one --worktree. A session
# outside the loop, the owner's own, is not changed. When Orca cannot be asked, the guard refuses,
# as its other loop checks do.
FORCE_MSG="Rule: the loop cleans up without force (CLAUDE.md: \"release the worker and remove its workspace and local branch ... Never with --force\"; KIT-253). A forced delete of a branch or a workspace can lose a worker's commits that are not pushed or not merged."
FORCE_FIX="Instead: run skills/coordinate/2026-12-06-cleanup-check.sh <run id> <dispatch id> first, and only on exit 0 remove the workspace with 'orca worktree rm --worktree path:<workspace> --delete-branch --json' (no --force), or 'git worktree remove <path>' without --force; delete a branch with 'git branch -d <branch>' after 'git merge --ff-only origin/main' has brought main up to date; make a new branch with 'git branch <name> <start>' (no -f) or 'git checkout -b' / 'git switch -c' (not -B or -C), which refuse to move one that exists; write git commands out in full, with no alias and no GIT_CONFIG_* variables. Only the coordinator's own scratch trial merges may be forced: a branch named trial-..., or a worktree under /private/tmp/."
# loop_session: 0 = a loop session (a worker or a bound coordinator), 1 = not (no handle, or Orca
# shows neither), 2 = Orca could not be asked.
loop_session() {
  [ -n "${ORCA_TERMINAL_HANDLE:-}" ] || return 1
  worker_state
  case "$WORKER_STATE" in yes) return 0 ;; no) ;; *) return 2 ;; esac
  coordinator_state
  case "$COORD_STATE" in yes) return 0 ;; no) return 1 ;; esac
  return 2
}
# under_scratch_tmp <path>: 0 when the path is absolute and its real folder is under /private/tmp/ or /tmp/.
under_scratch_tmp() {
  local p=$1 d
  case "$p" in /*) ;; *) return 1 ;; esac
  case "$p" in *'$'*|*'`'*) return 1 ;; esac
  d=$(cd -P -- "$p" 2>/dev/null && pwd -P) || return 1
  case "$d" in /private/tmp/?*|/tmp/?*) return 0 ;; esac
  return 1
}
# force_word_odd <place in W>: 0 when the word there holds something the shell changes after the
# guard reads it: a $ or backtick (quoted or not), or an unquoted pattern or braces.
force_word_odd() {
  local p=$1
  case "${W[$p]-}" in *'$'*|*'`'*) return 0 ;; esac
  case "$W_DOLS$W_DQDOLS$W_GLOBS" in *" $p "*) return 0 ;; esac
  return 1
}
# force_long <word without --> <full option name> <shortest prefix git or orca takes>: 0 when the
# word is the option or a prefix of it at least that long (git takes --forc for --force).
force_long() { [ "${#1}" -ge "$3" ] && [ "${2#"$1"}" != "$2" ]; }
lower_word() { printf '%s' "$1" | tr 'A-Z' 'a-z'; }
# git_alias_expand (KIT-256): when the git subcommand (GSUB, from git_parse) is an alias set on
# this same line with -c alias.<name>=<value> (git takes the last one, and compares names without
# regard to case), put the alias's words in front of GARGS as git does, up to 10 steps. GALIAS=1
# when it expanded one, and GALIAS_N is the number of words at the front of GARGS that came from an
# alias. GALIAS_ODD=1 when the alias the subcommand names cannot be read: its -c word holds a $, a
# backtick or a pattern, its value holds a quote, a backslash or a new line, starts with -, or is
# empty, it came from --config-env, or the chain is longer than 10. A ! shell alias is not
# expanded: git_arg_check already refuses one that names git, gh, orca or claude.
git_alias_expand() {
  GALIAS=0; GALIAS_N=0; GALIAS_ODD=0
  local i n=${#TA[@]} w v o step hit nm base
  local -a anames avals aodds words
  anames=(); avals=(); aodds=()
  base=$((${#W[@]} - n))
  for ((i = 0; i < n; i++)); do
    w=${TA[$i]}; o=0
    case "$w" in
      -c) i=$((i + 1)); v=${TA[$i]-}; force_word_odd $((base + i)) && o=1 ;;
      --config-env) i=$((i + 1)); v=${TA[$i]-}; o=1 ;;
      --config-env=*) v=${w#--config-env=}; o=1 ;;
      -C|--namespace|--git-dir|--work-tree) i=$((i + 1)); continue ;;
      -*) continue ;;
      *) break ;;
    esac
    case "$v" in [Aa][Ll][Ii][Aa][Ss].?*) ;; *) continue ;; esac
    nm=${v#*.}; nm=${nm%%=*}
    anames+=("$(lower_word "$nm")")
    case "$v" in *=*) avals+=("${v#*=}") ;; *) avals+=(""); o=1 ;; esac
    aodds+=("$o")
  done
  [ "${#anames[@]}" -gt 0 ] || return 0
  for ((step = 0; step < 10; step++)); do
    nm=$(lower_word "$GSUB"); hit=-1
    for ((i = 0; i < ${#anames[@]}; i++)); do [ "${anames[$i]}" = "$nm" ] && hit=$i; done
    [ "$hit" -ge 0 ] || return 0
    v=${avals[$hit]}
    case "$v" in '!'*) return 0 ;; esac
    if [ "${aodds[$hit]}" -eq 1 ]; then GALIAS_ODD=1; return 0; fi
    case "$v" in *[\'\"\\]*|*$'\n'*|-*) GALIAS_ODD=1; return 0 ;; esac
    read -r -a words <<<"$v"
    if [ "${#words[@]}" -eq 0 ]; then GALIAS_ODD=1; return 0; fi
    case "${words[0]}" in -*) GALIAS_ODD=1; return 0 ;; esac
    GSUB=${words[0]}
    GARGS=("${words[@]:1}" "${GARGS[@]}")
    GALIAS=1; GALIAS_N=$((GALIAS_N + ${#words[@]} - 1))
  done
  GALIAS_ODD=1
}
# git_config_alias_write (KIT-301), after git_parse and git_alias_expand found GSUB=config. $1 = the
# number of words at the front of GARGS that came from an alias. 0 when this 'git config' writes,
# or may write, an alias: CFG_KIND is "write" (CFG_VAL holds the value) or "rename" (a section
# renamed into alias), and CFG_ODD=1 when a word that decides it cannot be read: the key, the value,
# or an unquoted $ or pattern in an option place (the shell may split it into an option and a key).
# 1 for a read (--get*, -l, --list, get, list), an unset (--unset*, --remove-section, unset,
# remove-section), an edit, a write of a key outside alias, or a lone key (a read).
CFG_KIND=""; CFG_VAL=""; CFG_ODD=0
git_config_alias_write() {
  local na=$1 n=${#GARGS[@]} j p base w l rest ch mode="" end=0 skip=0 oddopt=0
  local -a pos pp
  pos=(); pp=(); CFG_KIND=""; CFG_VAL=""; CFG_ODD=0
  base=$((${#W[@]} - (n - na)))
  for ((j = 0; j < n; j++)); do
    w=${GARGS[$j]}
    if [ "$j" -ge "$na" ]; then p=$((base + j - na)); else p=-1; fi
    if [ "$end" -eq 0 ] && [ "$p" -ge 0 ]; then
      case "$W_DOLS$W_GLOBS" in *" $p "*) oddopt=1; skip=0; continue ;; esac
    fi
    if [ "$skip" -eq 1 ]; then skip=0; continue; fi
    if [ "$end" -eq 0 ]; then
      case "$w" in
        --|--end-of-options) end=1; continue ;;
        --no-*) continue ;;
        --get*|--li*) mode=read; continue ;;
        --un*|--rem*) mode=unset; continue ;;
        --ren*) mode=rename; continue ;;
        --*=*) continue ;;
        --*)
          l=${w#--}
          case "$l" in ed|edi|edit) mode=edit ;; esac
          # The options that take a value (git takes a long option's unique prefix).
          if force_long "$l" file 3 || force_long "$l" blob 2 || force_long "$l" type 1 || force_long "$l" default 1 ||
             force_long "$l" comment 1 || force_long "$l" value 1 || force_long "$l" url 2; then skip=1; fi
          continue ;;
        -?*)
          rest=${w#-}
          while [ -n "$rest" ]; do
            ch=${rest:0:1}; rest=${rest:1}
            case "$ch" in
              l) mode=read ;;
              e) mode=edit ;;
              f) [ -z "$rest" ] && skip=1; rest="" ;;   # -f <file>, or -f<file>
            esac
          done
          continue ;;
      esac
    fi
    if [ "${#pos[@]}" -eq 0 ] && [ -z "$mode" ]; then
      case "$w" in   # git 2.46's subcommands, first
        get|list) mode=read; continue ;;
        unset|remove-section) mode=unset; continue ;;
        edit) mode=edit; continue ;;
        rename-section) mode=rename; continue ;;
        set) mode=set; continue ;;
      esac
    fi
    pos+=("$w"); pp+=("$p")
  done
  case "$mode" in read|unset|edit) return 1 ;; esac
  if [ "$oddopt" -eq 1 ]; then CFG_KIND=write; CFG_ODD=1; return 0; fi
  [ "${#pos[@]}" -ge 2 ] || return 1
  if [ "$mode" = rename ]; then
    CFG_KIND=rename
    if [ "${pp[1]}" -ge 0 ] && force_word_odd "${pp[1]}"; then CFG_ODD=1; return 0; fi
    case "$(lower_word "${pos[1]}")" in alias|alias.*) return 0 ;; esac
    return 1
  fi
  CFG_KIND=write
  if [ "${pp[0]}" -ge 0 ] && force_word_odd "${pp[0]}"; then CFG_ODD=1; return 0; fi
  case "${pos[0]}" in [Aa][Ll][Ii][Aa][Ss].?*) ;; *) return 1 ;; esac
  if [ "${pp[1]}" -ge 0 ] && force_word_odd "${pp[1]}"; then CFG_ODD=1; return 0; fi
  CFG_VAL=${pos[1]}
  return 0
}
rule_force_delete() {
  local kind="" what="" del=0 force=0 odd=0 oddopt=0 unread=0 end=0 vnext=0 stdin=0 j n na=0 base p w l rest ch val="" nval=0 wrapped=0 exc=0 ref
  local rnext=0 rname="" list=0
  local -a args names
  names=(); args=(); GALIAS=0
  if tool_args git; then
    git_parse
    git_alias_expand
    na=$GALIAS_N
    if [ "$GALIAS_ODD" -eq 1 ]; then
      kind=alias; oddopt=1
    else
      case "$GSUB" in
        branch) kind=branch; args=("${GARGS[@]}") ;;
        update-ref) kind=updateref; args=("${GARGS[@]}") ;;
        checkout|switch) kind=$GSUB; args=("${GARGS[@]}") ;;   # KIT-301: -B and -C reset a branch
        config)   # KIT-301: a saved alias; git_config_alias_write reads the words, so args stays empty
          git_config_alias_write "$na" || return 0
          kind=config; oddopt=$CFG_ODD ;;
        worktree)
          [ "${#GARGS[@]}" -gt 0 ] || return 0
          if [ "$na" -gt 0 ]; then p=-1; else p=$((${#W[@]} - ${#GARGS[@]})); fi
          if [ "${GARGS[0]}" = remove ]; then kind=worktree
          elif [ "${GARGS[0]}" = add ]; then kind=wtadd   # KIT-471: -B resets a branch, as checkout -B does
          elif [ "$p" -ge 0 ] && force_word_odd "$p"; then kind=worktree; oddopt=1   # git worktree "$S" --force <path>
          else return 0
          fi
          args=("${GARGS[@]:1}"); [ "$na" -gt 0 ] && na=$((na - 1)) ;;
        *) return 0 ;;
      esac
    fi
  elif tool_args orca; then
    [ "${TA[0]-}" = worktree ] || return 0
    case "${TA[1]-}" in rm|remove|delete) kind=orca; args=("${TA[@]:2}") ;; *) return 0 ;; esac
  else
    return 0
  fi
  { [ -n "$TA_VIA" ] || [ "$VIA_WRAPPED" -gt 0 ] || [ "$GALIAS" -eq 1 ]; } && wrapped=1
  # The words in args after the first na (which came from an alias) are the last words of W.
  n=${#args[@]}; base=$((${#W[@]} - (n - na)))
  # KIT-301: with --list (or -l, alone or in a bundle before any -u) git branch reads its words as
  # patterns, and refuses a delete, move, copy or upstream change beside it.
  if [ "$kind" = branch ]; then
    for w in "${args[@]}"; do
      case "$w" in
        --|--end-of-options) break ;;
        --list) list=1 ;;
        --no-list) list=0 ;;
        --*) ;;
        -?*) rest=${w#-}; rest=${rest%%u*}; case "$rest" in *l*) list=1 ;; esac ;;
      esac
    done
  fi
  for ((j = 0; j < n; j++)); do
    w=${args[$j]}
    if [ "$j" -ge "$na" ]; then p=$((base + j - na)); else p=-1; fi
    # KIT-301: the name after checkout -B or switch -C (--force-create), whatever it holds.
    if [ "$rnext" -eq 1 ]; then rnext=0; rname=$w; continue; fi
    if [ "$vnext" -eq 1 ]; then
      # The value of an option that takes one. Quoted, a $ in it stays one word and is never a
      # flag (--contains "$SHA"); unquoted, the shell may split it into more words, a flag among
      # them. A readable value starting with - is read as a flag too, in case git does not take it.
      vnext=0
      if [ "$p" -ge 0 ]; then
        case "$W_DOLS$W_GLOBS" in *" $p "*) oddopt=1; continue ;; esac
        force_word_odd "$p" && continue
      fi
      case "$w" in -?*) ;; *) continue ;; esac
    elif [ "$p" -ge 0 ] && force_word_odd "$p"; then
      if [ "$end" -eq 1 ]; then odd=1; names+=("$w")
      elif [ "$list" -eq 1 ] && case "$W_DOLS$W_GLOBS" in *" $p "*) false ;; *) true ;; esac; then
        odd=1; names+=("$w")   # a quoted pattern of --list: one word, read only
      else oddopt=1; fi
      continue
    fi
    if [ "$end" -eq 1 ]; then names+=("$w"); continue; fi
    case "$kind:$w" in
      orca:--worktree|orca:--environment|orca:--pairing-code)
        # A value is one word: only an unquoted $ or pattern, which the shell may split into more
        # words (a --force among them), makes it odd. "path:$WS" stays one word.
        j=$((j + 1)); p=$((p + 1))
        case "$W_DOLS$W_GLOBS" in *" $p "*) oddopt=1 ;; esac
        [ "$w" = --worktree ] && { val=${args[$j]-}; nval=$((nval + 1)); } ;;
      orca:--worktree=*) val=${w#--worktree=}; nval=$((nval + 1)) ;;
      orca:--*)
        l=${w#--}; l=${l%%=*}
        force_long "$l" force 1 && force=1
        force_long "$l" allow-failed-archive-hook 1 && force=1   # removes anyway after a failed hook
        [ "$l" != worktree ] && force_long "$l" worktree 1 && nval=2 ;;   # a second selector, maybe
      orca:-?*) case "$w" in *f*) force=1 ;; esac ;;   # orca lists no -f; counted in case it takes one
      orca:*) ;;
      *:--|*:--end-of-options) end=1 ;;
      switch:--no-*|checkout:--*) ;;
      switch:--*)   # --force-create, or a prefix of it down to --force- (--force alone is another option)
        l=${w#--}
        if force_long "${l%%=*}" force-create 6; then
          force=1; case "$l" in *=*) rname=${l#*=} ;; *) rnext=1 ;; esac
        fi ;;
      checkout:-?*|switch:-?*)
        rest=${w#-}
        while [ -n "$rest" ]; do
          ch=${rest:0:1}; rest=${rest:1}
          case "$kind$ch" in
            checkoutB|switchC) force=1; if [ -n "$rest" ]; then rname=$rest; else rnext=1; fi; rest="" ;;
            checkoutb|switchc) rest="" ;;   # -b and -c take the rest of the word, or the next, as a new name
          esac
        done ;;
      wtadd:--no-*) ;;
      wtadd:--*)   # KIT-471: 'worktree add' has no long form of -B; --reason (or a prefix down to --rea) takes a value
        l=${w#--}
        case "$l" in *=*) ;; *) force_long "$l" reason 3 && vnext=1 ;; esac ;;
      wtadd:-?*)
        rest=${w#-}
        while [ -n "$rest" ]; do
          ch=${rest:0:1}; rest=${rest:1}
          case "$ch" in
            B) force=1; if [ -n "$rest" ]; then rname=$rest; else rnext=1; fi; rest="" ;;
            b) rest="" ;;   # -b takes the rest of the word, or the next, as a new name
          esac
        done ;;
      branch:-u|branch:--set-upstream-to|branch:--contains|branch:--no-contains|branch:--merged|branch:--no-merged|branch:--points-at|branch:--format|branch:--sort)
        vnext=1 ;;
      branch:--no-*|worktree:--no-*|updateref:--no-*) ;;
      branch:--*)
        l=${w#--}; l=${l%%=*}
        force_long "$l" delete 1 && del=1
        force_long "$l" force 2 && force=1 ;;
      worktree:--*) l=${w#--}; l=${l%%=*}; force_long "$l" force 1 && force=1 ;;
      updateref:--*) l=${w#--}; l=${l%%=*}; force_long "$l" stdin 1 && stdin=1 ;;
      updateref:-?*)
        rest=${w#-}
        while [ -n "$rest" ]; do
          ch=${rest:0:1}; rest=${rest:1}
          case "$ch" in d) del=1 ;; m) [ -z "$rest" ] && vnext=1; rest="" ;; esac
        done ;;
      *:-?*)
        rest=${w#-}
        while [ -n "$rest" ]; do
          ch=${rest:0:1}; rest=${rest:1}
          case "$kind$ch" in branchd) del=1 ;; branchD) del=1; force=1 ;; branchf|branchM|branchC|worktreef) force=1 ;; esac
        done ;;
      *) names+=("$w") ;;
    esac
  done
  # unread: a word the guard cannot read, where it matters. In git branch only in an option place,
  # or anywhere in a delete; in the removes and in update-ref anywhere.
  case "$kind" in
    branch) { [ "$oddopt" -eq 1 ] || { [ "$odd" -eq 1 ] && [ "$del" -eq 1 ]; }; } && unread=1 ;;
    checkout|switch|wtadd) ;;   # only a reset flag the guard reads counts (KIT-301 new-oq-5, KIT-471)
    *){ [ "$oddopt" -eq 1 ] || [ "$odd" -eq 1 ]; } && unread=1 ;;
  esac
  case "$kind" in
    alias) what="a git alias set on this line that the guard cannot read ('git <alias>')" ;;
    branch) { [ "$force" -eq 1 ] || [ "$unread" -eq 1 ]; } || return 0
            what="a forced delete, move, copy or reset of a branch ('git branch')" ;;
    worktree) { [ "$force" -eq 1 ] || [ "$unread" -eq 1 ]; } || return 0
              what="a forced remove of a worktree ('git worktree remove')" ;;
    checkout|switch) [ "$force" -eq 1 ] || return 0
                     what="a reset of a branch that may exist ('git $kind')" ;;
    wtadd) [ "$force" -eq 1 ] || return 0
           what="a reset of a branch that may exist ('git worktree add')" ;;
    config)
      if [ "$CFG_KIND" = rename ]; then what="a rename of a config section into alias, whose values the guard does not read ('git config')"
      else what="a git alias saved with git config ('git config')"; fi ;;
    orca) { [ "$force" -eq 1 ] || [ "$unread" -eq 1 ]; } || return 0
          what="a forced remove of a workspace ('orca worktree')" ;;
    updateref)
      ref=$(lower_word "${names[0]-}")
      if [ "$stdin" -eq 1 ]; then
        what="'git update-ref --stdin', whose lines (which can delete or move a branch) the guard cannot read"
      elif [ "$unread" -eq 1 ]; then
        what="a change to a ref ('git update-ref')"
      else
        case "$ref" in refs/heads/*|head|@) ;; *) return 0 ;; esac
        { [ "$del" -eq 1 ] || [ "${#names[@]}" -ge 2 ]; } || return 0
        what="a delete or move of a branch ref ('git update-ref')"
      fi ;;
  esac
  [ "$GALIAS" -eq 1 ] && what="$what, through an alias set on this line"
  loop_session
  case "$?" in
    1) return 0 ;;
    2) refuse "$FORCE_MSG This session has an Orca terminal handle, but the guard could not ask Orca whether it is a worker or a run's coordinator (Orca not running, or an answer it could not read), so it refuses $what. Instead: check that Orca is running ('orca orchestration worker-list --environment local --json'), then try again, without force."
       return 1 ;;
  esac
  if [ "$unread" -eq 1 ]; then
    refuse "$FORCE_MSG This is $what, or may be: a word holds a variable, a command or a pattern the guard cannot read, which could be the force flag. Instead: write every word out. $FORCE_FIX"
    return 1
  fi
  # KIT-301: a saved alias is refused when this rule refuses the same alias set with -c on the
  # line and given a branch, as a later use would ('git -c alias.x=<value> x refs/heads/<name>':
  # so 'update-ref -d' counts), read in a subshell so nothing here changes.
  if [ "$kind" = config ] && [ "$CFG_KIND" = write ]; then
    ( W=(git -c "alias.kit301-check=$CFG_VAL" kit301-check refs/heads/kit301-check); W_DOLS=" "; W_DQDOLS=" "; W_GLOBS=" "; VIA_WRAPPED=0
      rule_force_delete ) && return 0
    what="$what, whose value this rule refuses when the same alias is set with -c on the line"
  fi
  # The coordinator's own scratch trial merges, and nothing else.
  if [ "$wrapped" -eq 0 ] && is_coordinator; then
    case "$kind" in
      branch)
        if [ "${#names[@]}" -gt 0 ]; then
          exc=1
          for w in "${names[@]}"; do
            case "$w" in trial-?*) plain_word "$w" || exc=0 ;; *) exc=0 ;; esac
          done
        fi ;;
      checkout|switch|wtadd) case "$rname" in trial-?*) plain_word "$rname" && exc=1 ;; esac ;;   # the branch reset only (new-oq-4)
      worktree) [ "${#names[@]}" -eq 1 ] && under_scratch_tmp "${names[0]}" && exc=1 ;;
      orca) [ "$nval" -eq 1 ] && case "$val" in path:/*) under_scratch_tmp "${val#path:}" && exc=1 ;; esac ;;
    esac
    [ "$exc" -eq 1 ] && return 0
  fi
  refuse "$FORCE_MSG This session is in the loop, and this is $what. $FORCE_FIX"
  return 1
}

# KIT-301: git also reads config, aliases among it, from its environment: GIT_CONFIG_COUNT with
# GIT_CONFIG_KEY_<n> and GIT_CONFIG_VALUE_<n>, and GIT_CONFIG_PARAMETERS. An alias set there reaches
# git with no sign of an alias on the line. So in a loop session a line that sets one of them (in
# front of a command, after env, on its own, or after export, declare, typeset, local or readonly)
# and runs git is refused, in any order: scan_env_names marks the whole line, every line of it, and
# a nested body is marked here as the guard reads it; one read after the git is caught once the
# whole command is read (KIT-471, GITCFG_GIT). No trial exception.
GITCFG_RE='^GIT_CONFIG_(COUNT|PARAMETERS|KEY_[0-9]+|VALUE_[0-9]+)(\[[^]]*\])?(\+?=.*)?$'
GITCFG_SET=0
# KIT-471: GITCFG_GIT is 1 once any command of the whole line, nested ones too, runs git. A nested
# body (bash -c, eval) is marked only as the guard reaches it, so one that sets a variable after
# the git ran is caught by the check after check_command: the mark then covers every line and part.
GITCFG_GIT=0
git_config_env_set() {   # uses W. 0 when this command sets one of them.
  local i upto lead
  tool_args '//none//'; upto=$PROG_I; [ "$upto" -ge 0 ] || upto=${#W[@]}
  lead=${PROG##*/}
  case "$lead" in export|declare|typeset|local|readonly) upto=${#W[@]} ;; *) lead="" ;; esac
  for ((i = 0; i < upto; i++)); do
    [[ ${W[$i]} =~ $GITCFG_RE ]] || continue
    { [ -n "$lead" ] || is_assignment "${W[$i]}"; } && return 0
  done
  return 1
}
rule_git_config_env() {
  git_config_env_set && GITCFG_SET=1
  tool_args git || return 0
  GITCFG_GIT=1
  [ "$GITCFG_SET" -eq 1 ] || return 0
  git_config_env_refuse
}
git_config_env_refuse() {   # 0 outside the loop; else refuses (sets REASON) and returns 1.
  local what="git on a line that sets GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS, GIT_CONFIG_KEY_<n> or GIT_CONFIG_VALUE_<n>, which git reads as config: an alias set there runs a forced delete or reset with no sign of one on the line"
  loop_session
  case "$?" in
    1) return 0 ;;
    2) refuse "$FORCE_MSG This session has an Orca terminal handle, but the guard could not ask Orca whether it is a worker or a run's coordinator (Orca not running, or an answer it could not read), so it refuses $what. Instead: check that Orca is running ('orca orchestration worker-list --environment local --json'), then try again, without those variables."
       return 1 ;;
  esac
  refuse "$FORCE_MSG This session is in the loop, and this is $what. $FORCE_FIX"
  return 1
}

# G62: the main checkout must be able to catch up with GitHub's main, or tools that read it read a
# stale main. True only for exactly "git merge --ff-only origin/main" or
# "git -C <folder> merge --ff-only origin/main": no other option, no -c, no second argument. A
# fast-forward makes no new history. That origin/main is GitHub's main is the coordinator's step
# (it fetches from GitHub by the repo's name and compares the sha); ff_main_is_safe checks the rest.
ff_only_to_origin_main() {
  local n=${#TA[@]} i=0
  if [ "$n" -eq 5 ] && [ "${TA[0]}" = -C ]; then i=2
  elif [ "$n" -ne 3 ]; then return 1
  fi
  [ "${TA[$i]}" = merge ] && [ "${TA[$((i + 1))]}" = --ff-only ] && [ "${TA[$((i + 2))]}" = origin/main ]
}

# The words the guard counts are not always the words git gets: the tokenizer drops a word it reads
# as a redirection, even a quoted one such as '<sha>^{/!->x}', which bash passes on to git. So the
# exception is not derived from those words. The whole command text, blanks trimmed at both ends,
# must be exactly one of these fixed forms, and nothing else:
#   git merge --ff-only origin/main
#   git -C <folder> merge --ff-only origin/main
# with <folder> plain, only A-Za-z0-9._/- in it, or in double quotes, only A-Za-z0-9._/ - inside
# (the main checkout's path has a space); optionally followed by one of " 2>&1", " >/dev/null"
# or " 2>/dev/null". No quote, backslash, $, backtick, ;, &, |, (, <, newline or second command.
ff_raw_text_is_allowed() {   # $1 = the whole command text
  local t=$1 LC_ALL=C   # C, so that A-Z and a-z mean only those letters
  t=${t#"${t%%[![:blank:]]*}"}; t=${t%"${t##*[![:blank:]]}"}
  local re='^git( -C ([A-Za-z0-9._/-]+|"[A-Za-z0-9._/ -]+"))? merge --ff-only origin/main( 2>&1| >/dev/null| 2>/dev/null)?$'
  [[ $t =~ $re ]] || return 1
  # No ".." part in the folder: the guard's cd works ".." out on the path as typed, but git's chdir
  # follows a symlink first, so "link/.." can be one repo to the guard and another to git.
  local f=${BASH_REMATCH[2]}
  f=${f#\"}; f=${f%\"}
  case "/$f/" in */../*) return 1 ;; esac
  return 0
}

# A worker's workspace shares the main checkout's refs, config and hooks, and the allowed form runs
# with them. So the fast-forward is let through only when, in the folder it acts on:
#   - "origin/main" names only refs/remotes/origin/main, not a branch or tag a worker made with
#     that name, which git would pick first;
#   - the repo's config names no program git could run, such as a smudge filter a checkout runs
#     (repo_config_runs_nothing in skills/coordinate/2026-12-06-workspace.sh, the scripts' check);
#   - the repo's config turns on no file monitor and no submodule recursion (the allowed form
#     has no -c to turn them off);
#   - the hooks folder git uses holds no hook a fast-forward runs (pre-auto-gc too: a merge may
#     start gc --auto), nor the hooks a merge commit runs (pre-merge-commit, prepare-commit-msg,
#     commit-msg), in case a merge ever gets past the checks above;
#   - git is the command itself, not reached through a wrapper (rule_merge_on_protected_branch).
# And the command sets no variable (NAME=value) anywhere, such as GIT_DIR or HOME in front of git.
# Otherwise it sets FF_WHY and fails, and the merge is refused.
ff_main_is_safe() {   # $1 = the folder
  local d=$1 lib full hooks h
  FF_WHY=""
  [ -n "$d" ] || { FF_WHY="the guard cannot tell which folder"; return 1; }
  lib="${BASH_SOURCE[0]%/*}/../skills/coordinate/2026-12-06-workspace.sh"
  # shellcheck source=../skills/coordinate/2026-12-06-workspace.sh
  { [ -f "$lib" ] && . "$lib"; } || { FF_WHY="the guard cannot read the workspace safety helper"; return 1; }
  full=$(git "${SAFE_GIT_OPTS[@]}" -C "$d" rev-parse --symbolic-full-name origin/main 2>/dev/null)
  if [ "$full" != refs/remotes/origin/main ]; then
    FF_WHY="'origin/main' there is not only the remote-tracking ref refs/remotes/origin/main (a branch or tag of that name, or no such ref)"
    return 1
  fi
  repo_config_runs_nothing "$d" >/dev/null 2>&1 || { FF_WHY="the repo's config may run a program during the fast-forward"; return 1; }
  # The allowed form has no -c, so what safe_git turns off on the command line is checked here:
  # a file monitor the merge would run, and submodules it would check out with their own config.
  local extra
  extra=$(git "${SAFE_GIT_OPTS[@]}" -C "$d" config --show-scope --get-regexp '^(core\.fsmonitor|submodule\.recurse)$' 2>/dev/null \
    | awk -F'\t' '($1 == "local" || $1 == "worktree") { split($2, w, " "); v = substr($2, length(w[1]) + 2); if (v != "false") print w[1] }' | sort -u | paste -sd ' ' -)
  if [ -n "$extra" ]; then FF_WHY="the repo's config sets $extra, which the fast-forward would use"; return 1; fi
  hooks=$(git -c core.fsmonitor=false -C "$d" rev-parse --path-format=absolute --git-path hooks 2>/dev/null) \
    || { FF_WHY="the guard cannot find the hooks folder"; return 1; }
  for h in reference-transaction post-merge post-checkout post-index-change pre-auto-gc pre-merge-commit prepare-commit-msg commit-msg; do
    if [ -x "$hooks/$h" ]; then FF_WHY="the hooks folder has a $h hook, which a fast-forward or a merge would run"; return 1; fi
  done
  return 0
}

# Decision 23: no local git merge while on main or prod. Work reaches main through a merged pull request.
# The one exception is G62's fast-forward of main to origin/main (ff_only_to_origin_main), on main only.
rule_merge_on_protected_branch() {
  tool_args git || return 0
  # Only git typed as the command itself may take the exception. A wrapper the guard looks past
  # (xargs, env, sudo, nice, timeout, find -exec ...) can add or change git's arguments, so through
  # one the words the guard counts are not the words git gets: that merge is refused as any other.
  local direct=0
  [ -z "$TA_VIA" ] && [ "$VIA_WRAPPED" -eq 0 ] && direct=1
  git_parse
  [ "$GSUB" = merge ] || return 0
  resolve_branch "${GC[@]}"
  if [ "$direct" -eq 1 ] && [ "$BSTATE" = ok ] && [ "$BRANCH" = main ] && ff_only_to_origin_main; then
    # G62: the one merge allowed on main, a fast-forward to the remote-tracking origin/main.
    # First, the whole command text must be one of the fixed forms (ff_raw_text_is_allowed): the
    # words counted above may not be the words git gets.
    if ! ff_raw_text_is_allowed "$CMD"; then
      FF_WHY="the command is not exactly 'git merge --ff-only origin/main' or 'git -C <folder> merge --ff-only origin/main' (a plain or double-quoted folder with no '..' part, optionally one of 2>&1, >/dev/null, 2>/dev/null), with no quote, backslash or other command"
    # A variable set in front (GIT_DIR, GIT_CONFIG_*, HOME, XDG_CONFIG_HOME ...) could point git at
    # another repo or config, so any NAME=value word in the command refuses it.
    elif printf '%s' "$CMD_WORDS" | grep -Eq '(^|[[:space:];])[A-Za-z_][A-Za-z0-9_]*\+?='; then
      FF_WHY="the command sets a variable, so the guard cannot tell which repo or config git would use"
    elif printf '%s' "$CMD" | grep -Eq '\([[:space:]]*\)|(^|[^A-Za-z0-9_])(functions?|g?aliases|saliases|alias|expand_aliases|source|hash|enable|autoload)([^A-Za-z0-9_]|$)|(^|[;&|({]|then|do)[[:space:]]*\.[[:space:]]'; then
      # A shell function or alias named git, defined in the same command (bash or zsh, typed or read
      # from a file with source or "."), can add arguments the guard never counts; so can hash -p.
      FF_WHY="the command defines a shell function or alias, which could change what git gets"
    else
      ff_main_is_safe "$RDIR" && return 0
    fi
    refuse "Rule: no git merge on main or prod (decision 23), except the fast-forward to origin/main (G62), and the guard refuses that one here: $FF_WHY. Instead: remove what it names, or leave main as it is and read origin/main."
    return 1
  fi
  if is_protected_branch "$BRANCH"; then
    refuse "Rule: no git merge on main or prod (decision 23). You are on a protected branch. Instead: switch to your feature branch and open a pull request; the coordinator merges it into main with 'gh pr merge --merge'."
    return 1
  fi
  if [ "$BSTATE" = unknown ]; then
    refuse "Rule: no git merge on main or prod (decision 23). The guard cannot tell which branch this merge would change, so it refuses. Instead: run it from the repo folder with no cd to a variable, or use git -C <folder> with a literal path."
    return 1
  fi
  return 0
}

# Decisions 23 and 36: gh pr merge only by the coordinator's session, only into main, as a merge
# commit, from this repo (not a fork), with passing checks and a passed independent review of the
# exact head commit, which --match-head-commit must name. Rules changes are merged the same way
# (decision 36), and so are workflow changes (decision 51).
rule_pr_merge() {
  tool_args gh || return 0
  parse_args " -R --repo " "${TA[@]}"
  [ "${GP[0]-}" = pr ] && [ "${GP[1]-}" = merge ] || return 0
  refuse_unless_coordinator "$MERGE_RULE" "merge a pull request" || return 1
  parse_args " -R --repo -b --body -F --body-file -t --subject -A --author-email --match-head-commit " "${TA[@]}"
  local target=${GP[2]-} repo=$GV_REPO
  local f

  if ! { has_flag --merge || has_flag -m; }; then
    refuse "Rule: pull requests are merged with a merge commit (decisions 16 and 23). This command has no --merge. Instead: gh pr merge <number> --merge."
    return 1
  fi
  for f in --squash -s --rebase -r --admin --auto; do
    if has_flag "$f"; then
      refuse "Rule: pull requests are merged with a merge commit and no shortcuts (decisions 16 and 23). This command requests a blocked merge option. Instead: gh pr merge <number> --merge, once the checks pass."
      return 1
    fi
  done

  # Who gh acts for and which repo it acts on must be the ones the guard checks below.
  if printf '%s\n%s' "$CMD" "$CMD_WORDS" | grep -Eq '(^|[^A-Za-z0-9_])(GH_REPO|GH_HOST|GH_TOKEN|GITHUB_TOKEN|GH_ENTERPRISE_TOKEN|GITHUB_ENTERPRISE_TOKEN|GH_CONFIG_DIR|XDG_CONFIG_HOME)\+?='; then
    refuse "Rule: agents merge only under the conditions of decisions 23 and 36. This command sets GH_REPO, GH_HOST, GH_CONFIG_DIR, XDG_CONFIG_HOME or a GitHub token, so gh could merge a different pull request, or act as a different account, from the one the guard checks. Instead: run gh pr merge <number> --merge --match-head-commit <sha> with none of them set."
    return 1
  fi

  if [ -z "$target" ] && [ "$CURDIR_OK" -ne 1 ]; then
    refuse "Rule: agents merge only into main, only under the conditions of decisions 23 and 36. The guard cannot tell which pull request this is. Instead: name it, gh pr merge <number> --merge."
    return 1
  fi
  local args view number base state url changed fork
  args=(pr view)
  [ -n "$target" ] && args+=("$target")
  [ -n "$repo" ] && args+=(-R "$repo")
  if ! view=$(gh_run "${args[@]}" --json number,baseRefName,state,url,changedFiles,isCrossRepository 2>/dev/null); then
    refuse "Rule: agents merge only into main, only under the conditions of decisions 23 and 36. The guard could not look up the pull request with gh (not signed in, no such pull request, or no network), so it refuses. Instead: check 'gh auth status' and the number, then try again."
    return 1
  fi
  IFS=$'\t' read -r number base state url changed fork <<<"$("$JQ" -r '[.number, .baseRefName, .state, .url, .changedFiles, .isCrossRepository] | map(if . == null then "" else tostring end) | @tsv' <<<"$view" 2>/dev/null)"
  if [ -z "$number" ] || [ -z "$url" ]; then
    refuse "Rule: agents merge only into main, only under the conditions of decisions 23 and 36. The guard could not read the pull request. Instead: check 'gh pr view <number>' and retry once it shows the pull request."
    return 1
  fi

  if [ "$base" != main ]; then
    refuse "Rule: agents merge only into main; a person releases to production (decision 23). The pull request targets a different base branch. Instead: leave it open. A pull request into prod is merged by {owner}."
    return 1
  fi
  if [ "$fork" != false ]; then
    refuse "Rule: agents merge only pull requests from a branch of this repo (decision 36). The pull request comes from a fork, or the guard could not tell. Instead: leave it open for {owner}."
    return 1
  fi

  local rest host owner rname
  rest=${url#*://}; host=${rest%%/*}; rest=${rest#*/}; owner=${rest%%/*}; rest=${rest#*/}; rname=${rest%%/*}
  REPO_WHY=""
  own_run_repo "$owner/$rname" "merge a pull request" || return 1

  # Decision 51: a pull request that changes a workflow file is merged on the same conditions as
  # any other, so the guard no longer reads the list of changed files. Which workflow changes
  # still go to the owner (a deploy job, prod, a secret, wider token permissions, pull_request_target,
  # an unpinned third-party action, anything unclear) is merge-check's answer, and the review's
  # security reviewer names them; see skills/coordinate/2026-12-06-merge-check.sh.

  # Decision 36: the independent review is the gate. Only comments by the signed-in account that
  # are not hidden count. The newest of them whose first line starts "Coordinator review:" decides,
  # and it must be exactly "Coordinator review: PASS at <full 40-character head sha>", followed by
  # the end of the line or a character that is not a letter or digit. A later BLOCKED for the same
  # commit wins over an earlier PASS. comments(last: 100) always holds the newest comments.
  local q rv verdict head kind
  local fix="Instead: run the coordinator's review on this head commit and post its result first, as a comment whose first line is 'Coordinator review: PASS at <full 40-character head sha>', then try again."
  q='query($owner: String!, $name: String!, $number: Int!) { viewer { login } repository(owner: $owner, name: $name) { pullRequest(number: $number) { headRefOid comments(last: 100) { totalCount nodes { body createdAt isMinimized viewerDidAuthor author { login } } } } } }'
  rv=$(gh_run api graphql --hostname "$host" -f query="$q" -f owner="$owner" -f name="$rname" -F number="$number" 2>/dev/null) || rv=""
  verdict=$("$JQ" -r '
    .data as $d
    | (($d.viewer.login // "") | tostring | ascii_downcase) as $me
    | $d.repository.pullRequest as $pr
    | (($pr.headRefOid // "") | tostring | ascii_downcase) as $head
    | if ($head | test("^[0-9a-f]{40}$") | not) or $me == ""
         or ($pr.comments.nodes | type) != "array" or ($pr.comments.totalCount | type) != "number"
         or ($pr.comments.nodes | length) < ([$pr.comments.totalCount, 100] | min)
      then "unreadable"
      else
        ([ $pr.comments.nodes[]
           | select(type == "object" and .viewerDidAuthor == true and .isMinimized == false
                    and (((.author.login // "") | tostring | ascii_downcase) == $me))
           | {t: ((.createdAt // "") | tostring), l: ((.body // "") | tostring | (split("\n")[0] // "") | rtrimstr("\r"))}
           | select(.l | startswith("Coordinator review:")) ] | sort_by(.t) | last) as $r
        | $head + "\t"
          + (if $r == null then "none\t"
             elif ($r.l | test("^Coordinator review: PASS at [0-9A-Fa-f]{40}([^0-9A-Za-z]|$)"))
                  and (($r.l[28:68] | ascii_downcase) == $head) then "pass\t"
             else "other\t" end)
      end' <<<"$rv" 2>/dev/null) || verdict=unreadable
  IFS=$'\t' read -r head kind <<<"$verdict"
  case "$kind" in
    pass) ;;
    none)
      refuse "Rule: agents merge only after an independent review passes on the commit being merged (decision 36). The pull request has no comment from the signed-in account, not hidden, whose first line starts 'Coordinator review:'. $fix"
      return 1 ;;
    other)
      refuse "Rule: agents merge only after an independent review passes on the commit being merged (decision 36). The newest review comment is not a PASS on the full head commit. Only 'Coordinator review: PASS at <full head sha>' counts: a PASS for an older commit, a short sha, or a later BLOCKED does not. $fix"
      return 1 ;;
    *)
      refuse "Rule: agents merge only after an independent review passes on the commit being merged (decision 36). The guard could not read the head commit, the signed-in account and the newest comments of the pull request, so it refuses. $fix"
      return 1 ;;
  esac

  # The merge must name the commit the review passed on, so the head cannot move in between.
  if [ -z "$GV_MATCH" ]; then
    refuse "Rule: agents merge only the exact commit the review passed on (decision 36). This command has no --match-head-commit. Instead: gh pr merge <number> --merge --match-head-commit <sha>."
    return 1
  fi
  if [ "$(lower "$GV_MATCH")" != "$head" ]; then
    refuse "Rule: agents merge only the exact commit the review passed on (decision 36). --match-head-commit does not match the full head commit of the pull request. Instead: review the head commit, then gh pr merge <number> --merge --match-head-commit <sha>."
    return 1
  fi

  # The automated checks. 'gh pr checks' prints "no checks reported" (exit 1, nothing on stdout) when a repo has none.
  local errf chk err
  if ! errf=$(mktemp "${TMPDIR:-/tmp}/zeroe-guard.XXXXXX"); then
    refuse "Rule: agents merge only when the automated checks pass (decision 23). The guard could not read the check results locally. Instead: check that the temporary folder is writable and rerun 'gh pr checks <number>'."
    return 1
  fi
  chk=$(gh_run pr checks "$number" -R "$host/$owner/$rname" --json name,state,bucket 2>"$errf")
  err=$(cat "$errf"); rm -f "$errf"
  if "$JQ" -e 'type == "array"' >/dev/null 2>&1 <<<"$chk"; then
    if ! "$JQ" -e 'all(.[]; .bucket == "pass" or .bucket == "skipping")' >/dev/null 2>&1 <<<"$chk"; then
      refuse "Rule: agents merge only when the automated checks pass (decision 23). The pull request has checks that are failing or still running. Instead: wait until they pass, or fix the failure, then try again."
      return 1
    fi
  else
    case "$err" in
      *"no checks reported"*) ;;   # the repo has no checks at all: allowed
      *)
        refuse "Rule: agents merge only when the automated checks pass (decision 23). The guard could not read the checks for this pull request. Instead: run 'gh pr checks <number>' and retry after GitHub can report their status."
        return 1 ;;
    esac
  fi
  return 0
}

# Does the whole command (and every command nested in it) hold a match for the regex $1?
cmd_has() { printf '%s\n%s' "$CMD" "$CMD_WORDS" | grep -Eq "$1"; }

# Is the current command (W) one of the tools that can call GitHub's API directly? Sets WEB_TOOL.
WEB_TOOLS="curl wget http https xh"
web_tool() {
  local t
  for t in $WEB_TOOLS; do
    if tool_args "$t"; then WEB_TOOL=$t; return 0; fi
  done
  return 1
}
is_graphql() { printf '%s' "$1" | grep -Eq '(^|/)graphql([?#]|$)'; }
MERGE_MUTATIONS='mergePullRequest|enablePullRequestAutoMerge|mergeBranch'

# Decision 23: no merge through GitHub's API (the merge endpoint, the branch-merge endpoint, or GraphQL).
# The mutation names are searched for in the whole command, so a query kept in a variable is caught.
rule_api_merge() {
  local text
  if tool_args gh; then
    parse_args " -R --repo " "${TA[@]}"
    [ "${GP[0]-}" = api ] || return 0
  elif ! web_tool; then
    return 0
  fi
  text="${W[*]}"
  if printf '%s' "$text" | grep -Eq '/merges?([?#[:space:]"'"'"']|$)' || cmd_has "$MERGE_MUTATIONS"; then
    refuse "Rule: agents merge only with 'gh pr merge --merge', and only under the conditions of decisions 23 and 36. A merge through GitHub's API skips those checks. Instead: gh pr merge <number> --merge."
    return 1
  fi
  return 0
}

# Decision 36: only the coordinator posts, changes or hides a pull request or issue comment or
# review. The review comment is what lets a merge through. Workers report in their pull request
# description, so they never need these. The same tools are read as for a merge through the API.
rule_comments() {
  local what="" text endpoint form="" named="" target w first="" re='api\.github\.com/repos/([^/]+/[^/?#]+)'
  if tool_args gh; then
    parse_args " -R --repo " "${TA[@]}"
    case "${GP[0]-} ${GP[1]-}" in
      "pr comment"|"pr review"|"issue comment") what="run 'gh ${GP[0]} ${GP[1]}'"; form=gh ;;
      api*)
        parse_args "$GH_API_VALUE_FLAGS" "${TA[@]}"
        endpoint=${GP[1]-}; named=$GV_REPO
        if is_graphql "$endpoint"; then
          if cmd_has "$COMMENT_MUTATIONS"; then what="add, change or hide a comment or review through GraphQL"; form=graphql; fi
        elif gh_api_writes && printf '%s' "$endpoint" | grep -Eq "$COMMENT_ENDPOINT"; then
          what="write to a comments or reviews endpoint"; form=api
        fi ;;
    esac
  elif web_tool; then
    text="${W[*]}"
    if cmd_has "$COMMENT_MUTATIONS"; then
      what="add, change or hide a comment or review through GitHub's API"; form=graphql
    elif printf '%s' "$text" | grep -Eq "api\.github\.com/.*(repos/[^/]+/[^/]+|repositories/[0-9]+)/(.*/)?(comments|reviews)([/?#[:space:]\"']|$)"; then
      form=web
      if [ "$WEB_TOOL" = curl ]; then
        parse_args "$CURL_VALUE_FLAGS" "${TA[@]}"
        curl_writes && what="write a comment or review through GitHub's API"
      else
        what="call a comment or review address through GitHub's API with '$WEB_TOOL'"   # its method is not read: treated as a write
      fi
    fi
  fi
  [ -n "$what" ] || return 0
  refuse_unless_coordinator "$MERGE_RULE" "$what" || return 1

  # KIT-511: the repo the comment goes to must be this run's own (own_run_repo).
  REPO_OUT=""; REPO_WHY=""
  case "$form" in
    gh)   # a pull request or issue address names it, else -R, else the folder's origin
      parse_args " -R --repo -b --body -F --body-file " "${TA[@]}"
      target=${GP[2]-}
      if [[ $target =~ ^https://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/(pull|issues)/[0-9]+([/?#].*)?$ ]]; then
        REPO_OUT=${BASH_REMATCH[1]}
      elif [[ $target == *://* ]]; then
        REPO_WHY="the target is not a https://github.com/<owner>/<name>/pull/<number> address"
      elif [ -n "$GV_REPO" ]; then
        repo_named "$GV_REPO"
      else
        repo_of_folder
      fi ;;
    api)   # repos/<owner>/<name>/..., where {owner}/{repo} is filled in from -R or the folder
      if [[ $endpoint =~ (^|/)repos/([^/]+/[^/?#]+) ]]; then
        if [ "${BASH_REMATCH[2]}" = "{owner}/{repo}" ]; then
          if [ -n "$named" ]; then repo_named "$named"; else repo_of_folder; fi
        else
          repo_named "${BASH_REMATCH[2]}"
        fi
      else
        REPO_WHY="the endpoint does not name repos/<owner>/<name>"
      fi ;;
    web)   # every api.github.com address in the command must name the same repos/<owner>/<name>
      for w in "${W[@]}"; do
        case "$w" in *api.github.com*) ;; *) continue ;; esac
        if [[ $w =~ $re ]]; then repo_named "${BASH_REMATCH[1]}"; else REPO_OUT=""; REPO_WHY="the endpoint does not name repos/<owner>/<name>"; fi
        [ -n "$REPO_OUT" ] || break
        if [ -n "$first" ] && [ "$(lower "$first")" != "$(lower "$REPO_OUT")" ]; then
          REPO_OUT=""; REPO_WHY="it names more than one repo"; break
        fi
        first=$REPO_OUT
      done ;;
    *) REPO_WHY="a GraphQL mutation names a node id, not a repo; use gh pr comment or gh api repos/<owner>/<name>/... instead" ;;
  esac
  own_run_repo "$REPO_OUT" "$what"
}

# Values of a flag in TA. $1 = a flag. Fills OV with each value given as "$1 v" or "$1=v".
flag_values() {
  local i=0 n=${#TA[@]} w
  OV=()
  while [ "$i" -lt "$n" ]; do
    w=${TA[$i]}
    case "$w" in
      "$1") OV+=("${TA[$((i + 1))]-}"); i=$((i + 2)); continue ;;
      "$1"=*) OV+=("${w#*=}") ;;
    esac
    i=$((i + 1))
  done
}
has_word() { local w; for w in "${TA[@]}"; do case "$w" in "$1"|"$1"=*) return 0 ;; esac; done; return 1; }
holds_code() { case "$1" in *'$'*|*'`'*) return 0 ;; esac; return 1; }   # a variable or a command the guard cannot read
url_host() {   # the host of a URL, lower case: https://user@Host:8080/x -> host
  local u=$1
  case "$u" in *://*) u=${u#*://} ;; esac
  u=${u%%/*}; u=${u%%\?*}; u=${u##*@}; u=${u%%:*}
  lower "$u"
}

WGET_VALUE_FLAGS=" -O --output-document -o --output-file -a --append-output -U --user-agent --header --post-data --post-file --body-data --body-file --method -P --directory-prefix -t --tries -T --timeout --user --password -e --execute -i --input-file -B --base --referer --load-cookies --save-cookies "
# Defined once and read by rule_hidden_addresses and web_writes. Only flags that take a value: a
# flag that takes none, listed here, would hide the address that follows it. Session 136 added
# -P --history-print --cert-key-pass --ssl --ciphers --boundary --default-scheme --format-options
# --response-charset --response-mime --raw.
HTTPIE_VALUE_FLAGS=" -a --auth -A --auth-type -o --output --session --session-read-only --verify --cert --cert-key --proxy --print -p --pretty -s --style --timeout --max-redirects -P --history-print --cert-key-pass --ssl --ciphers --boundary --default-scheme --format-options --response-charset --response-mime --raw "

# Decision 36: the guard must be able to read where a call to GitHub's API goes and what a
# GraphQL query does, or a merge or comment could hide in a variable, a command or a file.
rule_hidden_addresses() {
  local msg="Rule: the guard reads where every call to GitHub's API goes and what every GraphQL query does (decision 36)."
  local endpoint v j n w host gh=0 hidden_body=0
  local -a urls bodies
  if tool_args gh; then
    parse_args " -R --repo " "${TA[@]}"
    [ "${GP[0]-}" = api ] || return 0
    parse_args "$GH_API_VALUE_FLAGS" "${TA[@]}"
    endpoint=${GP[1]-}
    if holds_code "$endpoint"; then
      refuse "$msg The address holds a variable or a command, so the guard cannot read it. Instead: write the address out, such as repos/<owner>/<repo>/pulls/<number>."
      return 1
    fi
    is_graphql "$endpoint" || return 0
    j=0; n=${#TA[@]}
    while [ "$j" -lt "$n" ]; do
      w=${TA[$j]}; v=""
      case "$w" in
        -f|-F|--field|--raw-field) v=${TA[$((j + 1))]-}; j=$((j + 1)) ;;
        --field=*|--raw-field=*) v=${w#*=} ;;
        -f?*|-F?*) v=${w:2} ;;
      esac
      case "$v" in
        query=*)
          v=${v#query=}
          if holds_code "$v"; then
            refuse "$msg This GraphQL query holds '\$' or a backtick: a variable, a command such as \$(cat q.graphql), or a GraphQL variable, so the guard cannot read it. Instead: write the whole query out in single quotes, with its values in it, and no GraphQL variables."
            return 1
          fi
          case "$v" in
            *'{'*) ;;
            *) refuse "$msg This GraphQL query has no '{', so it is not written out in the command. Instead: write the whole query out in single quotes."; return 1 ;;
          esac ;;
      esac
      j=$((j + 1))
    done
    return 0
  fi

  web_tool || return 0
  urls=(); bodies=()
  case "$WEB_TOOL" in
    curl)
      if has_word -K || has_word --config; then
        refuse "$msg 'curl -K' reads its address and data from a file the guard cannot see. Instead: write the address and data out in the command."
        return 1
      fi
      parse_args "$CURL_VALUE_FLAGS --url " "${TA[@]}"
      urls=("${GP[@]}")
      flag_values --url; urls+=("${OV[@]}")
      for w in -d --data --data-raw --data-binary --data-ascii --data-urlencode --json -F --form -T --upload-file; do
        flag_values "$w"; bodies+=("${OV[@]}")
      done ;;
    wget)
      if has_word -i || has_word --input-file || has_word -e || has_word --execute; then
        refuse "$msg 'wget -i' and 'wget -e' read addresses or settings the guard cannot see. Instead: write the address out in the command."
        return 1
      fi
      parse_args "$WGET_VALUE_FLAGS" "${TA[@]}"
      urls=("${GP[@]}")
      for w in --post-data --post-file --body-data --body-file; do
        flag_values "$w"; bodies+=("${OV[@]}")
      done ;;
    *)   # http, https, xh: [METHOD] URL [items...]
      parse_args "$HTTPIE_VALUE_FLAGS" "${TA[@]}"
      j=0
      case "${GP[0]-}" in *[!A-Z]*|"") ;; *) j=1 ;; esac
      urls=("${GP[$j]-}")
      bodies=("${GP[@]:$((j + 1))}") ;;
  esac
  for w in "${urls[@]}"; do
    [ -n "$w" ] || continue
    host=$(url_host "$w")
    if holds_code "$w"; then
      case "$host" in
        ""|*'$'*|*'`'*|*github*)
          refuse "$msg The address holds a variable or a command, and it could be GitHub's API. Instead: write the address out."
          return 1 ;;
      esac
    fi
    case "$host" in *github*) gh=1 ;; esac
  done
  for v in "${bodies[@]}"; do
    case "$v" in *'$'*|*'`'*|@*|*=@*) hidden_body=1 ;; esac
  done
  if [ "$gh" -eq 1 ] && [ "$hidden_body" -eq 1 ] && printf '%s' "${urls[*]}" | grep -q graphql; then
    refuse "$msg This GraphQL call takes its query from a variable, a command or a file. Instead: write the query out in the command."
    return 1
  fi
  return 0
}

# Read a command nested in another one (bash -c, eval, env -S, orca --command), as its own command.
check_nested() {   # $1 = command text
  if [ "$DEPTH" -ge 4 ]; then
    refuse "Rule: the guard reads every command a command would run (decision 36). This one is nested more than four deep. Instead: run the inner command itself."
    deny "$REASON"
  fi
  local saved_dir=$CURDIR saved_ok=$CURDIR_OK saved_branch=$BRANCH_NOW saved_red=$RED_TARGETS saved_group=$W_GROUP saved_gcut=$W_GCUT saved_globs=$W_GLOBS saved_dols=$W_DOLS saved_dqdols=$W_DQDOLS
  local -a saved_w saved_ta
  local saved_optcd=$W_OPTCD saved_hstr=$W_HSTR saved_hd=$W_HEREDOC saved_piped=$W_PIPED saved_last=$LAST_TEXT saved_ps=$W_PROCSUB
  saved_w=("${W[@]}"); saved_ta=("${TA[@]}")
  DEPTH=$((DEPTH + 1)); OPTCD_OUTER=$((OPTCD_OUTER + saved_optcd))
  check_command "$1"
  DEPTH=$((DEPTH - 1)); OPTCD_OUTER=$((OPTCD_OUTER - saved_optcd)); W_OPTCD=$saved_optcd
  W_HSTR=$saved_hstr; W_HEREDOC=$saved_hd; W_PIPED=$saved_piped; LAST_TEXT=$saved_last; W_PROCSUB=$saved_ps
  W=("${saved_w[@]}"); TA=("${saved_ta[@]}"); CURDIR=$saved_dir; CURDIR_OK=$saved_ok; BRANCH_NOW=$saved_branch; RED_TARGETS=$saved_red; W_GROUP=$saved_group; W_GCUT=$saved_gcut; W_GLOBS=$saved_globs; W_DOLS=$saved_dols; W_DQDOLS=$saved_dqdols
}

# Decision 36: the guard tells the coordinator from a worker by ORCA_TERMINAL_HANDLE, and finds
# orca by ORCA_CLI_BIN_DIR. No session may set, unset or strip them, or clear the environment
# around claude, gh or orca, or it could start one that the guard takes for another session.
rule_terminal_handle() {
  local n=${#W[@]} i=0 w first="" all=0 j m rest ch clears=0 split="" t
  local msg="Rule: the ORCA_TERMINAL_HANDLE variable tells the guard whether a session is the coordinator or a worker (decision 36), so no command sets, unsets or strips it, or clears the environment ('env -i', 'exec -c') around claude, gh or orca. Instead: run the command as it is, in this session."
  while [ "$i" -lt "$n" ]; do   # the words in front of the command: VAR=value
    case "${W[$i]}" in [A-Za-z_]*=*) i=$((i + 1)) ;; *) first=${W[$i]##*/}; break ;; esac
  done
  case "$first" in env|sudo|doas|command|builtin|exec|nohup|time|nice|timeout|stdbuf|export|declare|typeset|local|readonly|unset) all=1 ;; esac
  for ((i = 0; i < n; i++)); do
    w=${W[$i]}
    if [ "$all" -eq 0 ]; then case "$w" in [A-Za-z_]*=*) ;; *) break ;; esac; fi
    case "$w" in
      ORCA_TERMINAL_HANDLE=*|ORCA_TERMINAL_HANDLE+=*|-uORCA_TERMINAL_HANDLE|--unset=ORCA_TERMINAL_HANDLE)
        refuse "$msg"; return 1 ;;
      ORCA_TERMINAL_HANDLE)
        case "$first" in unset|env|export|declare|typeset|local|readonly) refuse "$msg"; return 1 ;; esac ;;
    esac
    # A name the guard cannot read ($'ORCA_TERMINAL_HANDLE=...', "$X=...") could be an ORCA_
    # variable, in a command that runs claude, gh or orca (security review 10).
    if [ "$RUNS_TOOLS" -eq 1 ]; then
      case "$w" in *=*)
        if holds_code "${w%%=*}"; then
          case "$first" in *=*|env|export|declare|typeset|local|readonly) refuse "$msg A variable's name here holds a \$ or a backtick, so it could be ORCA_TERMINAL_HANDLE."; return 1 ;; esac
          [ "$i" -eq 0 ] && { refuse "$msg"; return 1; }
        fi ;;
      esac
    fi
  done

  # unset, export -n and declare +x with a variable as the name: the guard cannot tell what they remove.
  for t in unset export declare typeset; do
    tool_args "$t" || continue
    local unexport=0 named=0
    [ "$t" = unset ] && unexport=1
    for w in "${TA[@]}"; do
      case "$t:$w" in
        export:-*n*|declare:+*x*|typeset:+*x*) unexport=1 ;;
      esac
      holds_code "$w" && named=1
    done
    if [ "$unexport" -eq 1 ] && [ "$named" -eq 1 ]; then
      refuse "$msg '$t' with a variable as the name could remove ORCA_TERMINAL_HANDLE. Instead: name the variable you mean."
      return 1
    fi
  done

  # exec -c runs a program with an empty environment. Agents never need it.
  if tool_args exec; then
    j=0; m=${#TA[@]}
    while [ "$j" -lt "$m" ]; do
      w=${TA[$j]}
      case "$w" in
        --) break ;;
        -a) j=$((j + 1)) ;;   # -a <name> takes a value
        -*c*) refuse "$msg"; return 1 ;;
        -*) ;;
        *) break ;;
      esac
      j=$((j + 1))
    done
  fi

  # env: read its flags, skipping the value of each one that takes a value.
  tool_args env || return 0
  j=0; m=${#TA[@]}
  while [ "$j" -lt "$m" ]; do
    w=${TA[$j]}
    case "$w" in
      -i|-|--ignore-environment) clears=1 ;;
      -S|--split-string) split=${TA[$((j + 1))]-}; j=$((j + 1)) ;;
      -u|-C|-P|--unset|--chdir) j=$((j + 1)) ;;
      --split-string=*) split=${w#*=} ;;
      --*) ;;
      -*)
        rest=${w#-}
        while [ -n "$rest" ]; do
          ch=${rest:0:1}; rest=${rest:1}
          case "$ch" in
            i) clears=1 ;;
            u|C|P) if [ -z "$rest" ]; then j=$((j + 1)); fi; rest="" ;;
            S) if [ -z "$rest" ]; then split=${TA[$((j + 1))]-}; j=$((j + 1)); else split=$rest; fi; rest="" ;;
          esac
        done ;;
      *) break ;;
    esac
    j=$((j + 1))
  done
  if [ "$clears" -eq 1 ] && [ "$RUNS_TOOLS" -eq 1 ]; then refuse "$msg"; return 1; fi
  if [ -n "$split" ]; then check_nested "env $split"; fi   # env -S 'a b' runs 'a b' as a command line
  return 0
}

# Decision 36: ORCA_ variables tell the guard who is asking and where orca is. A command that runs
# claude, gh or orca never sets or mentions one, so it cannot point a new session at a fake orca
# or give it another session's terminal. Checked once, on the whole command.
rule_orca_variables() {
  [ "$RUNS_TOOLS" -eq 1 ] || return 0
  case "$CMD $CMD_WORDS" in *ORCA_*) ;; *) return 0 ;; esac
  refuse "Rule: ORCA_ variables, such as ORCA_TERMINAL_HANDLE and ORCA_CLI_BIN_DIR, tell the guard who is asking and where Orca is (decision 36), so a command that runs claude, gh or orca never sets or mentions one. Instead: write the value out, for example the terminal handle from your brief, and leave ORCA_ variables alone."
  return 1
}

# Fix round 2 (R2-B2): environment variables that start claude the way a refused flag does. Claude
# Code's environment variables page (code.claude.com/docs/en/env-vars, read 12 Dec 2026):
# CLAUDE_CODE_SIMPLE is "Equivalent to passing --bare"; CLAUDE_CODE_SAFE_MODE starts safe mode, as
# --safe-mode; CLAUDE_CODE_RESTRICTED is "the same as passing --restricted"; CLAUDE_CODE_PLUGIN_CACHE_DIR
# overrides the plugins root, so the kit's plugin, and this guard, would not load. A command that
# starts claude never sets or mentions one, in any form. Checked once, on the whole command.
CLAUDE_OFF_VARS="CLAUDE_CODE_SIMPLE CLAUDE_CODE_SAFE_MODE CLAUDE_CODE_RESTRICTED CLAUDE_CODE_PLUGIN_CACHE_DIR"
rule_claude_env() {
  [ "$RUNS_CLAUDE" -eq 1 ] || return 0
  local v hit=""
  shopt -s nocasematch
  for v in $CLAUDE_OFF_VARS; do
    case "$CMD $UNQUOTED $CMD_WORDS" in *"$v"*) hit=$v; break ;; esac
  done
  shopt -u nocasematch
  [ -n "$hit" ] || return 0
  refuse "Rule: no session starts claude with its hooks, its plugins or its user settings off (decisions 36 and 97). $hit does that as an environment variable (Claude Code docs, environment variables), so a command that starts claude never sets or mentions $CLAUDE_OFF_VARS. Quoted words count, since a quoted word can be a shell's script, so a commit message or pull request text that names both claude and one of them counts too. Instead: start claude without it; for text, put it in a file (git commit -F, gh --body-file)."
  return 1
}

# Decision 36: the guard must know which program a command runs. A program named by a variable,
# a command, a pattern or braces ($G, `x`, /opt/homebrew/bin/g?, {gh,}) could be gh, claude or
# orca. This runs only on a command that holds one of the guarded words (see needs_guard).
rule_program_name() {
  local last=$((${#W[@]} - 1))
  tool_args '//none//' && return 0
  # A glob group cut out of the program word (orc(a), /opt/homebrew/bin/g(h)), or standing where
  # the program should be (sudo (orca)), names a program the guard never reads (review 11). An
  # array assignment, x=(a b), is not a program.
  if { [ "$W_GCUT" -eq 1 ] && [ "$PROG_I" -eq "$last" ]; } || { [ "$W_GROUP" -eq 1 ] && [ -z "$PROG" ] && case "${W[$last]-}" in *=) false ;; *) true ;; esac; }; then
    refuse "Rule: the guard must know which program a command runs (decision 36). The program word here holds a ( ) glob group, which the shell matches after the guard reads it, so it could be gh, claude or orca. $PLAIN_FIX"
    return 1
  fi
  case "$PROG" in
    ""|"["|"[["|"}") return 0 ;;
    *[[:print:]]*) ;;
    *) return 0 ;;   # only control characters, such as the Escape key 'orca terminal send' types
  esac
  # zsh runs =orca as the orca on PATH, ~o as the path in the variable o, and orc#a or orca~x as
  # globs (QA review 9, reviews 11): a program word must be plain.
  # Session 43: the guard now reads every line with a $ in it (needs_guard). Where main's guard read
  # none of the line ($EDITOR notes.md, "$PY" -I x.py), a program in a variable the line never sets
  # comes from the session's environment, which no command changes, so it stays allowed.
  if [ "$FAST_BEFORE43" -eq 1 ] && [[ $PROG =~ ^\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?$ ]] && ! var_tainted "${BASH_REMATCH[1]}"; then
    return 0
  fi
  if ! plain_word "$PROG" "@+:"; then
    refuse "Rule: the guard must know which program a command runs (decision 36). The guard cannot read the program name: it is a variable, a command, a pattern, braces, a zsh =name or ~name, or a zsh glob, so it could be gh, claude or orca. $PLAIN_FIX"
    return 1
  fi
  return 0
}

# Decision 36: the guard reads gh's and git's command words (pr merge, push) to decide. A command
# word the shell changes after the guard reads it ($S, a backtick, a glob, or a $'...' escape such
# as $'m\145rge') could be merge or push, so it is refused (security review 9).
rule_hidden_command_words() {
  local w t i off
  # Session 43 (KIT-134, R4, T6a, C1): the release, database and sleep rules and the orca rules
  # read these programs' command words too, so the leading words (up to the first option) must be
  # plain, and a ( ) glob group in the command is refused, as for gh. npm, pnpm, yarn and bun:
  # the command word, and the script name after run.
  for t in orca wrangler vercel netlify fly flyctl pmset npm pnpm yarn bun; do
    tool_args "$t" || continue
    if [ "$W_GROUP" -eq 1 ]; then
      refuse "Rule: the guard must read $t's command words (decision 36). This command holds a ( ) glob group, which the shell matches after the guard reads it. $PLAIN_FIX"
      return 1
    fi
    case "$t" in
      npm|pnpm|yarn|bun)
        parse_args " -w --workspace --prefix -C --cwd --dir --filter -F --registry --userconfig --loglevel -e --eval -p --print " "${TA[@]}"
        w=${GP[1]-}; case "${GP[0]-}" in run|run-script) ;; *) w="" ;; esac
        for w in "${GP[0]-}" "$w"; do
          if [ -n "$w" ] && ! plain_word "$w" "@+:"; then
            refuse "Rule: the guard must read $t's command word and script name (decision 36). The guard cannot read a command word: it is a variable, a command, a pattern or a zsh glob, so it could be publish or a deploy script. $PLAIN_FIX"
            return 1
          fi
        done ;;
      *)
        for w in "${TA[@]:0:2}"; do   # the command word and its subcommand (orca automations show)
          case "$w" in -*) break ;; esac
          if ! plain_word "$w"; then
            refuse "Rule: the guard must read $t's command words (decision 36). The guard cannot read a command word: it is a variable, a command, a pattern or a zsh glob, so it could be deploy, send or disablesleep. $PLAIN_FIX"
            return 1
          fi
        done ;;
    esac
    # Session 43 (C3): an unquoted $B in an orca command is split by the shell into words the
    # guard never sees, such as a second --to. The coordinator's own commands keep their exemption.
    if [ "$t" = orca ]; then
      if [ -z "$TA_VIA" ] && [ "$VIA_WRAPPED" -eq 0 ]; then
        case "$WORKER_ORCA_READS" in *" ${TA[0]-}:${TA[1]-} "*) continue ;; esac
      fi
      off=$((${#W[@]} - ${#TA[@]}))
      for ((i = 0; i < ${#TA[@]}; i++)); do
        case "$W_DOLS" in *" $((off + i)) "*) ;; *) continue ;; esac
        worker_state; [ "$WORKER_STATE" = no ] && break   # the coordinator, or a session Orca started no worker on
        refuse "Rule: the guard must read every word of an orca command (decision 36). An argument holds an unquoted variable or command, which the shell may split into more options (a second --to or --terminal) after the guard reads it. Instead: put it in double quotes (\"\$B\"), or write the value out."
        return 1
      done
    fi
  done
  for t in gh git claude; do tool_args "$t" && break; t=""; done
  [ -n "$t" ] || return 0
  # Session 43 (T6b): unquoted braces with a comma or .. in a gh or git word ({--base,prod}) are
  # made into several words after the guard reads them, so an option and its value can hide.
  off=$((${#W[@]} - ${#TA[@]}))
  for ((i = 0; i < ${#TA[@]}; i++)); do
    case "$W_GLOBS" in *" $((off + i)) "*) ;; *) continue ;; esac
    case "${TA[$i]}" in
      *'{'*,*'}'*|*'{'*..*'}'*)
        refuse "Rule: the guard must read $t's words (decision 36). An argument is a brace list the shell makes into several words after the guard reads it. Instead: write each word out, or quote the braces."
        return 1 ;;
    esac
  done
  # A ( ) glob group in a gh, git or claude command (gh pr merg(e), gh pr (merge), claude --ba(re))
  # is cut there, so the guard never reads the word the shell makes of it (review 11).
  if [ "$W_GROUP" -eq 1 ]; then
    refuse "Rule: the guard must read $t's command words and flags (decision 36). This command holds a ( ) glob group, which the shell matches after the guard reads it. $PLAIN_FIX"
    return 1
  fi
  if [ "$t" = gh ]; then
    parse_args " -R --repo " "${TA[@]}"
    # The second word only outside 'gh api', where it is the address, which rule_hidden_addresses
    # reads, and may hold gh's own {owner} and {repo}.
    w=${GP[1]-}; [ "${GP[0]-}" = api ] && w=""
    for w in "${GP[0]-}" "$w"; do
      if [ -n "$w" ] && ! plain_word "$w"; then
        refuse "Rule: the guard must read gh's command words (decision 36). The guard cannot read a command word: it is a variable, a command, a pattern or a zsh glob, so it could be merge or a comment. $PLAIN_FIX"
        return 1
      fi
    done
  elif [ "$t" = git ]; then
    git_parse
    if [ -n "$GSUB" ] && ! plain_word "$GSUB"; then
      refuse "Rule: the guard must read git's command word (decision 36). The guard cannot read the Git subcommand: it is a variable, a command, a pattern or a zsh glob, so it could be push or merge. $PLAIN_FIX"
      return 1
    fi
  fi
  return 0
}

# Decision 36: any session could start claude (claude, -p, -c, -r). A new
# claude inherited the handle and loaded the same plugins, including this guard.
# No session, the coordinator's included, could start claude with a flag that turned off its
# hooks, its plugins or its user settings: --bare, --safe-mode, --restricted, --setting-sources,
# --mcp-config, and --settings unless it names the coordinator's settings file (below).
# Decision 97 (revises decision 40's list): permission modes stay open. --dangerously-skip-permissions,
# --allow-dangerously-skip-permissions and every --permission-mode value (bypassPermissions,
# acceptEdits, auto among them) were allowed because this PreToolUse guard ran before the
# permission check in every mode (Claude Code docs, permissions: "PreToolUse hooks run before the
# permission prompt"; "A hook that exits with code 2 stops the tool call before permission rules are
# evaluated"; read 12 Dec 2026). A --permission-mode with no value or a variable is still refused, so
# the guard knows what it allows. The same holds for claude reached through npx or a versioned binary.
# Fix round 2: bypass (--dangerously-skip-permissions, --allow-dangerously-skip-permissions,
# --permission-mode bypassPermissions) is only for the coordinator's session and a person's own: a
# worker's session may not (decided by the coordinator, 12 Dec 2026, under decision 32). And a
# bypass start is the whole command, or the coordinator's restart (R2-B2).
CLAUDE_FIX="Normal Claude starts keep hooks active. Bypass permissions are for the coordinator's and owner's own sessions, as a Claude start that is the whole command."
SETTINGS_KEYS="permissions, skipDangerousModePermissionPrompt, model and effortLevel"
rule_claude_flags() {
  tool_args claude || return 0
  local i n=${#TA[@]} base=$((PROG_I + 1)) w v bad="" nset=0 byp=""
  # Fix round 2 (R2-B3, R2-B2): a start with bypass permissions is checked before anything else.
  # The coordinator's settings file (its defaultMode is bypassPermissions) is checked below.
  for ((i = 0; i < n; i++)); do
    w=${TA[$i]}
    case "$w" in
      --dangerously-skip-permissions|--allow-dangerously-skip-permissions|--permission-mode=bypassPermissions) byp=$w ;;
      --permission-mode) [ "${TA[$((i + 1))]-}" = bypassPermissions ] && byp="$w bypassPermissions" ;;
    esac
  done
  if [ -n "$byp" ]; then
    # Decided by the coordinator, 12 Dec 2026, under decision 32: a worker runs in auto mode, and a
    # session it starts must keep that check, so a worker's session starts no bypass claude, as on
    # main. Only the coordinator's session and a person's own (no handle) may. A handle Orca cannot
    # place is refused too.
    worker_state
    if [ "$WORKER_STATE" != no ]; then
      refuse "Rule: a worker's session starts no claude with bypass permissions (decision 97, decided by the coordinator on 12 Dec 2026 under decision 32). '$byp' would start one, and a worker's sessions keep auto mode's check. This session's Orca terminal is a supervised worker, or Orca could not say it is not one. Instead: start claude without $byp, for example with --permission-mode default, dontAsk or plan. $CLAUDE_FIX"
      return 1
    fi
  fi
  for ((i = 0; i < n; i++)); do
    w=${TA[$i]}
    # KIT-104 (security review N2): a word with an unquoted * ? [ or { becomes file names or other
    # words after the guard reads it, so a file named --bare or --settings={...} would reach claude
    # as a flag the guard never saw. Quoted, the same signs are plain text, as in a prompt.
    case "$W_GLOBS" in *" $((base + i)) "*)
      # QA note N5 (fix round 2): ${NAME} is a variable, not a glob; it is refused all the same,
      # with its own reason.
      case "$w" in *'${'*)
        refuse "Rule: the guard must read every word a new claude starts with (decisions 36 and 97). An argument holds a variable in braces, \${...}, whose value the guard never sees, so it could be --bare or --settings=... . Instead: write the value out."
        return 1 ;;
      esac
      refuse "Rule: the guard must read every word a new claude starts with (decisions 36 and 97). An argument holds an unquoted * ? [ or {, which the shell turns into file names or other words after the guard reads it, so a file named --bare or --settings=... would reach claude as a flag. Instead: quote the word, or write the names out."
      return 1 ;;
    esac
    case "$w" in
      --dangerously-skip-permissions|--allow-dangerously-skip-permissions) continue ;;
      --bare|--safe-mode|--restricted|--setting-sources|--setting-sources=*|--mcp-config|--mcp-config=*)
        bad=${w%%=*} ;;
      --settings|--settings=*)
        nset=$((nset + 1))
        if [ "$w" = --settings ]; then v=${TA[$((i + 1))]-}; else v=${w#*=}; fi
        if [ "$nset" -gt 1 ]; then
          SETTINGS_WHY="--settings is given more than once"
        elif claude_settings_ok "$v"; then
          # Fix round 2 (R2-B3): the file starts claude in bypassPermissions, so not for a worker.
          worker_state
          [ "$WORKER_STATE" = no ] && continue
          SETTINGS_WHY="this session's Orca terminal is a supervised worker, or Orca could not say it is not one, and the file starts claude with bypass permissions, which a worker's session may not (decided by the coordinator on 12 Dec 2026 under decision 32)"
        fi
        refuse "Rule: a new claude takes --settings only as the coordinator's settings file, coordinator-settings.json in the kit's state folder (decision 97), because another settings file could turn off its hooks, its plugins or its user settings. Here $SETTINGS_WHY. Instead: start claude without --settings, or as the whole command: claude ... --settings <kit-state>/coordinator-settings.json, with nothing before or after it, or as the --command of an 'orca terminal create' that is the whole command (CLAUDE_CONFIG_DIR='<an account's orcaProfileHome>' may stand in front of claude there), while the file's top-level keys are only $SETTINGS_KEYS. $CLAUDE_FIX"
        return 1 ;;
      --permission-mode|--permission-mode=*)
        if [ "$w" = --permission-mode ]; then v=${TA[$((i + 1))]-}; else v=${w#*=}; fi
        case "$v" in
          default|dontAsk|plan|acceptEdits|auto|manual|bypassPermissions) continue ;;   # bypass is checked above
        esac
        refuse "Rule: the guard must know which permission mode a new claude starts in (decision 97). '--permission-mode' has no value, or a value that is not one of the modes written out. Instead: write the mode out: default, acceptEdits, plan, auto, dontAsk, manual or bypassPermissions."
        return 1 ;;
      -*'$'*|-*'`'*) bad=$w ;;   # a flag the guard cannot read, such as $'--bare' (security review 10)
      -*) plain_word "${w%%=*}" || bad=$w   # --{bare,x} or --ba?e could become --bare (review 12)
          [ -n "$bad" ] || continue ;;
      *) continue ;;
    esac
    refuse "Rule: no session starts claude with a flag that turns off its hooks, its plugins or its user settings (decisions 36 and 97). This option could let the new session run commands this guard never sees. Instead: leave it out. $CLAUDE_FIX --settings is allowed only as the coordinator's coordinator-settings.json in the kit's state folder, with top-level keys only $SETTINGS_KEYS."
    return 1
  done
  # Fix round 2 (R2-B2): a bypass start must be the whole command (lone_claude_start), or the
  # --command of the coordinator's restart (restart_claude_start, with at most
  # CLAUDE_CONFIG_DIR=<an account's profile home> in front). Anything in front of claude (a
  # VAR=value, env, exec, command, nohup, bash -c), and any other command beside it (export,
  # declare -x, set -a, typeset -x), could change what the new session loads: CLAUDE_CODE_SIMPLE
  # turns hooks off, CLAUDE_CONFIG_DIR points at a config folder without the kit. Checked after the
  # flags, so a refused flag keeps its own reason.
  if [ -n "$byp" ] && ! lone_claude_start && ! restart_claude_start; then
    refuse "Rule: a claude start with bypass permissions must be the whole command (decision 97), because a variable set in front of it or beside it (CLAUDE_CODE_SIMPLE, CLAUDE_CONFIG_DIR) or a wrapper around it could turn its hooks off, and with bypass nothing else would stop a command. '$byp' here comes with a ; & | < > ( ) { } \$ \` * ? [ or line break, a word in front of claude, or a shell, wrapper or command around it. Instead: run the claude start alone, as its own command, or, for the coordinator's restart, as the --command of an 'orca terminal create' that is the whole command (CLAUDE_CONFIG_DIR='<an account's orcaProfileHome>' may stand in front of claude there). $CLAUDE_FIX"
    return 1
  fi
  return 0
}

# Decision 97: --settings is allowed only as the coordinator's settings file, the path written out in
# full: ${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}/coordinator-settings.json, exactly. The file must be a
# regular file, not a symlink, holding a JSON object whose top-level keys are all on a short list
# (permissions, skipDangerousModePermissionPrompt, model, effortLevel). That keeps out hooks and
# disableAllHooks (hooks off), enabledPlugins (could turn this kit's plugin off) and env (could set
# CLAUDE_CODE_SIMPLE, the switch behind --bare, or change the session's handle).
# The guard reads the file before the command runs, so the claude start must be the whole command
# (lone_claude_start), or the --command of an orca terminal create that is the whole command
# (restart_claude_start). Otherwise the same command could rewrite the file between the check and
# the start. Sets SETTINGS_WHY when it says no.
SETTINGS_WHY=""
claude_settings_ok() {   # $1 = the --settings value
  local want="${ZEROE_AGENTIC_DIR:-${HOME:-}/.zeroe-agentic}/coordinator-settings.json"
  SETTINGS_WHY=""
  case "$want" in /*) ;; *) SETTINGS_WHY="the kit's state folder is not a full path"; return 1 ;; esac
  if [ "$1" != "$want" ]; then
    SETTINGS_WHY="the settings argument is not the literal path to coordinator-settings.json"; return 1
  fi
  if ! lone_claude_start && ! restart_claude_start; then
    SETTINGS_WHY="the claude start is not the whole command: it has a ; & | < > ( ) { } \$ \` * ? [ or line break, a word in front of claude, or a shell, wrapper or command around it"; return 1
  fi
  if ! { [ -f "$want" ] && [ ! -L "$want" ] && [ -r "$want" ]; }; then
    SETTINGS_WHY="coordinator-settings.json is missing, unreadable or a link"; return 1
  fi
  if ! "$JQ" -s -e 'length == 1 and (.[0] | type == "object" and ((keys - ["permissions", "skipDangerousModePermissionPrompt", "model", "effortLevel"]) | length == 0))' \
    "$want" >/dev/null 2>&1 </dev/null; then
    SETTINGS_WHY="coordinator-settings.json is not one JSON object whose top-level keys are all among $SETTINGS_KEYS"; return 1
  fi
  return 0
}
lone_claude_start() {   # 0 when the whole command is one plain claude start
  [ "$DEPTH" -eq 0 ] || return 1
  case "$CMD" in *[';&|<>(){}$`*?[']*|*$'\n'*|*$'\r'*) return 1 ;; esac
  # zsh's extended globs (^x, x~y, x#) can become file names such as --bare too (security review,
  # fix round 2), and a # could start a comment.
  case "$CMD" in *[\^~#]*) return 1 ;; esac
  tool_args claude || return 1
  [ "${W[0]-}" = "$PROG" ]
}
# KIT-104 (B1): the coordinator restarts by starting its successor in a new Orca tab:
#   orca terminal create --worktree "path:<repo>" --title <t> --command "CLAUDE_CONFIG_DIR='<profile home>' claude --model ... --dangerously-skip-permissions --settings <state folder>/coordinator-settings.json" --json
# That nested start passes only when rule_orca_commands found the orca command to be the whole
# command (RESTART_OK), and the --command value is one plain claude start, with nothing in front of
# claude but at most one CLAUDE_CONFIG_DIR=<folder>, the folder being an account's orcaProfileHome
# in the profile or the default config folder ($HOME/.claude). Any other nested start with
# --settings (bash -c, eval, env, exec, xargs, orca terminal send) stays refused.
restart_claude_start() {
  [ "$DEPTH" -eq 1 ] && [ "$RESTART_OK" -eq 1 ] || return 1
  local rc=$RESTART_CMD
  # KIT-136 (decision 100): the handover, 'orca orchestration run-use --id <run> && <a claude start>'.
  if handover_split "$rc"; then
    may_hand_over || return 1
    handover_start_ok "$HANDOVER_REST"; return $?
  fi
  # '#' too: a shell that reads --command with comments off (interactive zsh) would pass '# --bare' on.
  # '!' too: history expansion in an interactive shell could add words (security review 2, note 3).
  case "$rc" in *[';&|<>(){}$`*?[#!']*|*$'\n'*|*$'\r'*) return 1 ;; esac
  # A trailing backslash would join the shell's next line to the claude start (QA note N6, fix round 2),
  # and so would a quote left open: the tab's shell would wait for the rest, and a later
  # 'orca terminal send' could close it and add --bare (security review, fix round 2). So no
  # backslash and no " at all (so the count of ' is exact: "'" would hide one), an even number of ',
  # and no zsh extended glob (^ ~). The kit's restart quotes only its CLAUDE_CONFIG_DIR, with '.
  case "$rc" in *'\'*|*'"'*|*[\^~]*) return 1 ;; esac
  local sq=${rc//[!\']/}
  [ $((${#sq} % 2)) -eq 0 ] || return 1
  tool_args claude || return 1
  [ "${W[0]-}" = "$PROG" ] && return 0
  [ "${#W[@]}" -ge 2 ] && [ "${W[1]}" = "$PROG" ] || return 1
  case "${W[0]}" in CLAUDE_CONFIG_DIR=/*) ;; *) return 1 ;; esac
  config_dir_ok "${W[0]#CLAUDE_CONFIG_DIR=}"
}
# KIT-136 (decision 100): the coordinator's handover. The outgoing coordinator, bound to its run,
# opens its successor's tab with one whole command:
#   orca terminal create --worktree "path:<repo>" --title coordinator --json --command "orca orchestration run-use --id <run> && <a claude start>"
# The new tab's own shell binds that tab to the run, and only then starts Claude in it, so nobody
# types a bind and no session binds another by --from (OQ-191). Who may: the session Orca shows,
# by run-current, as the coordinator of that same run and not a worker (decision 114,
# may_hand_over; the nested run-use is checked by rule_run_use too).
# Orca not answering refuses.
# What may follow the bind is kept open on purpose (the owner, 12 Dec 2026): any claude start, after
# any VAR=value words, with any flags and prompt, so a change to the model, effort, autocompact,
# permission mode, settings or account never needs a guard change. What stays refused there is
# what every claude start is refused (hooks, plugins or user settings off, an ORCA_ variable, a
# settings file that is not the coordinator's, a config folder not in the profile), and anything
# chained after the start: it would run in the bound shell outside Claude's guard.
# handover_split <text>: 0 when the text starts with 'orca orchestration run-use --id <run>',
# optionally --json and --environment local, then ' && ', single spaces; sets HANDOVER_RUN and
# HANDOVER_REST (what follows).
HANDOVER_RE='^orca orchestration run-use --id (run_[A-Za-z0-9_]+)( --json| --environment local)* && (.+)$'
# may_hand_over: 0 when this session may start a coordinator for HANDOVER_RUN: the coordinator of
# that same run, including a trusted bot already bound as its coordinator.
may_hand_over() {
  is_coordinator && [ "$COORD_RUN" = "$HANDOVER_RUN" ]
}
handover_split() {
  HANDOVER_RUN=""; HANDOVER_REST=""
  [[ $1 =~ $HANDOVER_RE ]] || return 1
  HANDOVER_RUN=${BASH_REMATCH[1]}; HANDOVER_REST=${BASH_REMATCH[3]}
}
# handover_start_ok <text>: 0 when the text is one claude start and nothing else. Read with W, the
# words of the start as the guard split them. Quoted text ('...') may hold anything but a quote;
# outside it, no sign that chains, redirects, substitutes, globs, comments or expands history.
handover_text_ok() {   # the text alone: one plain command, VAR=value words, then the word claude
  local r=$1 u sq w
  case "$r" in *'\'*|*'"'*|*$'\n'*|*$'\r'*) return 1 ;; esac
  sq=${r//[!\']/}
  [ $((${#sq} % 2)) -eq 0 ] || return 1
  u=$r
  while [[ $u =~ ^([^\']*)\'[^\']*\'(.*)$ ]]; do u="${BASH_REMATCH[1]}Q${BASH_REMATCH[2]}"; done
  case "$u" in *[';&|<>(){}$`*?[#!']*|*[\^~]*|*$'\t'*) return 1 ;; esac
  for w in $u; do
    [ "$w" = claude ] && return 0
    [[ $w =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || return 1
  done
  return 1
}
handover_start_ok() {
  local i
  handover_text_ok "$1" || return 1
  tool_args claude || return 1
  for ((i = 0; i < ${#W[@]}; i++)); do
    [ "${W[$i]}" = "$PROG" ] && return 0
    [[ ${W[$i]} =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || return 1
    case "${W[$i]}" in
      CLAUDE_CONFIG_DIR=*)
        case "${W[$i]#CLAUDE_CONFIG_DIR=}" in /*) ;; *) return 1 ;; esac
        config_dir_ok "${W[$i]#CLAUDE_CONFIG_DIR=}" || return 1 ;;
    esac
  done
  return 1
}
# $1 = a folder. 0 when it is $HOME/.claude or an account's orcaProfileHome in the profile, and its
# own settings.json, if any, neither turns all hooks off nor turns the kit's plugin off.
config_dir_ok() {
  local d=$1 h reader="${BASH_SOURCE[0]%/*}/../skills/coordinate/2026-12-11-profile.py"
  if [ -e "$d/settings.json" ]; then
    "$JQ" -e '(.disableAllHooks == true) or ((.enabledPlugins // {}) | to_entries | any((.key | ascii_downcase | startswith("zeroe-agentic")) and .value == false))' \
      "$d/settings.json" >/dev/null 2>&1 </dev/null && return 1
    "$JQ" -e 'type == "object" and ((.enabledPlugins // {}) | type == "object")' "$d/settings.json" >/dev/null 2>&1 </dev/null || return 1
  fi
  [ -n "${HOME:-}" ] && [ "$d" = "$HOME/.claude" ] && return 0
  [ -f "$reader" ] && [ -x /usr/bin/python3 ] || return 1
  while IFS= read -r h; do
    case "$h" in '~/'*) h="${HOME:-}/${h#'~/'}" ;; esac
    case "$h" in /*) [ "$d" = "$h" ] && return 0 ;; esac
  done < <(/usr/bin/python3 -I "$reader" get accounts 2>/dev/null </dev/null | "$JQ" -r '.[]? | .orcaProfileHome? | strings' 2>/dev/null)
  return 1
}

# Decision 97 (KIT-104, B2): the coordinator's settings file is read when claude starts, not when the
# guard checks it, so no command writes, moves, copies or links it. A write redirection to it
# (> >> >| <> &>, joined to the word before it or not) is refused as the command is read
# (settings_write_check). A command that names it passes only when it plainly reads or reports:
# its program is first (no wrapper such as script, time, sudo or xargs in front), on the reader list
# below, and nothing in the whole command pipes into xargs. So commit messages, pull request text,
# orca mail, searches and cat may name it. Further limits: find not with -exec, -execdir, -ok, -okdir,
# -delete or -fprint; rg not with --pre; git only for commit, log, show, diff, grep, status and
# blame, never with --git-dir or --work-tree, and never with the name after or in an output option;
# gh only with the name inside a --title, --body, --message or --subject value (or -t, -b, -m).
# cp, mv, ln, tee, dd, touch, sed, a VAR=... assignment and every other program are refused. A
# claude start that names it in --settings is checked by rule_claude_flags. Write the file with the
# Write or Edit tool. A name spelt with a pattern, a variable or a command substitution, or a
# background job left by an earlier command, is the same admitted gap as a script file (the threat
# model at the top; open items new-4 and new-5 of session 38).
SETTINGS_READERS=" cat head tail grep egrep fgrep rg jq ls stat file wc diff cmp shasum md5 sha256sum git gh orca claude echo printf test [ [[ find realpath readlink basename dirname "
SETTINGS_FIX="Instead: write the file with the Write or Edit tool. Reading it (cat, grep, jq) and naming it in a commit message, pull request text or orca mail are fine."
rule_coordinator_settings() {
  local w hit=0 b prev="" i n
  shopt -s nocasematch
  for w in "${W[@]}"; do [[ $w == *coordinator-settings* ]] && { hit=1; break; }; done
  # Fix round 2 (R2-B1): tokenize no longer cuts a word at '>' when a quote comes before it, as in
  # printf '{...}'>file. Such a word with a '>' before the name may be a write redirection to it.
  for w in "${W[@]}"; do [[ $w == *'>'*coordinator-settings* ]] && settings_write_check "$w"; done
  # And printf '{...}'> file, with a space after the '>': the word kept whole ends in > (or >|), and
  # the word after it is where the shell writes (security review, fix round 2).
  for w in "${W[@]}"; do
    case "$prev" in *'>'|*'>|') settings_write_check "$w" ;; esac
    prev=$w
  done
  prev=""
  shopt -u nocasematch
  [ "$hit" -eq 1 ] || return 0
  tool_args '//none//'
  b=${PROG##*/}
  case "$SETTINGS_READERS" in *" $b "*) ;; *) b="" ;; esac
  [ -n "$TA_VIA" ] && b=""   # a wrapper in front (script's log file, time -o) can write a file it names
  case " $CMD_WORDS " in *[' /']xargs' '*) b="" ;; esac   # the name piped into xargs cp ...
  # QA note N2 (fix round 2): a GIT_ variable anywhere in the command (GIT_EXTERNAL_DIFF, GIT_PAGER,
  # GIT_CONFIG_PARAMETERS, GIT_CONFIG_COUNT with GIT_CONFIG_KEY_n and GIT_CONFIG_VALUE_n) can make
  # git run a program that writes the file.
  [[ " $CMD $UNQUOTED $CMD_WORDS " =~ [^A-Za-z0-9_][Gg][Ii][Tt]_[A-Za-z0-9_] ]] && b=""
  # HOME and XDG_CONFIG_HOME set or exported anywhere point git at another config (security review pass 2).
  [[ " $CMD $UNQUOTED $CMD_WORDS " =~ [^A-Za-z0-9_](HOME|XDG_CONFIG_HOME)\+?= ]] && b=""
  # Any VAR=value in front of the program (HOME=, XDG_CONFIG_HOME= point git at another config).
  # Not for claude: its --settings is checked by rule_claude_flags, which allows only the lone start
  # and the coordinator's restart with CLAUDE_CONFIG_DIR= in front.
  if [ "$b" != claude ]; then
    for ((i = 0; i < PROG_I; i++)); do is_assignment "${W[$i]}" && b=""; done
  fi
  n=${#W[@]}
  case "$b" in
    find) for w in "${W[@]}"; do case "$w" in -exec|-execdir|-ok|-okdir|-delete|-fprint|-fprint0|-fprintf|-fls) b="" ;; esac; done ;;
    rg) for w in "${W[@]}"; do case "$w" in --pre|--pre=*) b="" ;; esac; done ;;
    git)
      TA=("${W[@]:$((PROG_I + 1))}"); git_parse
      case "$GSUB" in commit|log|show|diff|grep|status|blame) ;; *) b="" ;; esac
      # -c and --config-env can set a program git runs (core.fsmonitor, diff.external), -O runs a
      # pager on the matched files, --ext-diff and --textconv run configured programs (security review 2).
      for w in "${W[@]}"; do
        case "$w" in --git-dir|--git-dir=*|--work-tree|--work-tree=*|-c|-c?*|--config-env|--config-env=*|-O|-O?*|--open-files-in-pager|--open-files-in-pager=*|--ext-diff|--textconv|--no-index) b="" ;; esac
      done
      shopt -s nocasematch
      for w in "${W[@]}"; do
        if [[ $w == *coordinator-settings* ]]; then
          case "$prev" in -o|-O|--output|--output-directory) b="" ;; esac
          case "$w" in --output=*|--output-directory=*|-o?*|-O?*) b="" ;; esac
        fi
        prev=$w
      done
      shopt -u nocasematch ;;
    gh)
      shopt -s nocasematch
      for ((i = PROG_I + 1; i < n; i++)); do
        w=${W[$i]}
        [[ $w == *coordinator-settings* ]] || { prev=$w; continue; }
        case "$prev" in --title|-t|--body|-b|--message|-m|--subject) prev=$w; continue ;; esac
        case "$w" in --title=*|--body=*|--message=*|--subject=*) prev=$w; continue ;; esac
        b=""; break
      done
      shopt -u nocasematch ;;
  esac
  [ -n "$b" ] && return 0
  refuse "Rule: no command writes, moves, copies or links the coordinator's coordinator-settings.json (decision 97). The guard checks that file when a claude start names it, and claude reads it later, so a change in between would reach claude unchecked. A command that names it must plainly read or report: cat, head, tail, grep, rg, jq, ls, stat, wc, diff, echo, git commit, log, show, diff or status, gh with the name only in a --title or --body, orca or claude, typed first with no wrapper and no xargs. The command does not match those forms. $SETTINGS_FIX"
  return 1
}
settings_write_check() {   # $1 = a word a write redirection names. Refuses when it is the settings file.
  shopt -s nocasematch
  if [[ $1 == *coordinator-settings* ]]; then
    shopt -u nocasematch
    refuse "Rule: no command writes, moves, copies or links the coordinator's coordinator-settings.json (decision 97). The guard checks that file when a claude start names it, and claude reads it later, so a change in between would reach claude unchecked. This command writes it with a redirection. $SETTINGS_FIX"
    deny "$REASON"
  fi
  shopt -u nocasematch
}

# KIT-104 (B4, security review N3): the kit's plugin carries this guard. 'claude plugin disable' or
# 'uninstall' of zeroe-agentic (any form: zeroe-agentic, zeroe-agentic@zeroe), 'claude plugin disable
# --all', a disable with no plugin named, and 'claude plugin marketplace remove zeroe' would turn the
# guard off for every later session. 'claude plugin update', 'install', 'enable', 'marketplace
# update' and other plugins are left alone: those are the owner's or the kit update's (claude plugin
# --help, read 12 Dec 2026: disable [plugin] with -a/--all, uninstall|remove <plugin>,
# marketplace remove|rm <name>).
rule_claude_plugin() {
  tool_args claude || return 0
  local i n=${#TA[@]} w all=0 kit="" rm="" k sub="" sub2="" hit=""
  local -a pos
  pos=()
  for ((i = 0; i < n; i++)); do
    w=${TA[$i]}
    case "$w" in
      -s|--scope) i=$((i + 1)) ;;
      --all) all=1 ;;
      --*) ;;
      -*) case "$w" in *a*) all=1 ;; esac ;;
      *) pos+=("$w") ;;
    esac
  done
  shopt -s nocasematch
  for w in "${pos[@]}"; do
    case "$w" in disable|uninstall|remove|rm) rm=$w ;; esac
    [[ ${w%%@*} == zeroe-agentic || $w == zeroe ]] && kit=$w
  done
  shopt -u nocasematch
  # Any order, any spelling of the command word: a kit name beside a removing word is refused.
  if [ -n "$rm" ] && [ -n "$kit" ]; then hit="$rm $kit"; fi
  k=-1
  for ((i = 0; i < ${#pos[@]}; i++)); do
    case "${pos[$i]}" in plugin|plugins) k=$i; break ;; esac
  done
  if [ -z "$hit" ] && [ "$k" -ge 0 ]; then
    sub=${pos[$((k + 1))]-}; sub2=${pos[$((k + 2))]-}
    if [ -n "$sub" ] && ! plain_word "$sub"; then
      hit=$sub   # a command word the guard cannot read could be disable
    elif [ "$sub" = marketplace ] && [ -n "$sub2" ] && ! plain_word "$sub2"; then
      hit="marketplace $sub2"
    else
      case "$sub:$sub2" in
        disable:*|uninstall:*|remove:*|marketplace:remove|marketplace:rm)
          [ "$sub" = disable ] && [ "$all" -eq 1 ] && hit="disable --all"
          i=$((k + 2)); [ "$sub" = marketplace ] && i=$((k + 3))
          [ "$i" -lt "${#pos[@]}" ] || hit="$sub${sub2:+ $sub2} (no name given)"
          for ((; i < ${#pos[@]}; i++)); do plain_word "${pos[$i]}" "@+:" || hit="$sub${sub2:+ $sub2} ${pos[$i]}"; done ;;
      esac
    fi
  fi
  [ -n "$hit" ] || return 0
  refuse "Rule: no session disables or uninstalls the kit's plugin, zeroe-agentic, or removes its marketplace, zeroe (decision 36, KIT-104). The plugin carries this guard, so this plugin operation could turn it off for every later session: a name the guard cannot read, no name, or --all counts as the kit's. Instead: leave the kit's plugin on. Updating it ('claude plugin marketplace update zeroe', 'claude plugin update zeroe-agentic@zeroe'), installing, enabling, and other plugins by name are fine; {owner} turns the kit off, if ever, by hand."
  return 1
}

# Decision 36: find runs the program after -exec, -execdir, -ok and -okdir. The guard reads it the
# way it reads bash -c, so 'find . -exec gh pr merge ...' meets the same rules as gh typed alone.
rule_find_exec() {
  tool_args find || return 0
  local w seg="" on=0
  for w in "${TA[@]}" ";"; do
    if [ "$on" -eq 1 ]; then
      case "$w" in
        ";"|"+") VIA_WRAPPED=$((VIA_WRAPPED + 1)); check_nested "$seg"; VIA_WRAPPED=$((VIA_WRAPPED - 1)); seg=""; on=0 ;;
        *) seg+="$(printf '%q' "$w") " ;;
      esac
      continue
    fi
    case "$w" in -exec|-execdir|-ok|-okdir) on=1 ;; esac
  done
  return 0
}

# Decision 36: no new Terminal window or app. Commands run there never reach the guard.
rule_launchers() {
  local msg="Rule: an agent does not start programs outside its own session (decision 36): a new Terminal window, app or script runs commands the guard never sees. Instead: run the command here, in this session."
  local w lw
  if tool_args osascript; then refuse "$msg ('osascript' can drive Terminal and other apps.)"; return 1; fi
  tool_args open || return 0
  for w in "${TA[@]}"; do
    case "$w" in
      --*) ;;
      -*[ab]*) refuse "$msg (this 'open' option starts an app.)"; return 1 ;;
    esac
    lw=$(lower "$w"); lw=${lw%/}
    case "$lw" in
      *.app|*.command|*.terminal|*.tool) refuse "$msg (this target starts an app or a script.)"; return 1 ;;
    esac
  done
  return 0
}

# Decision 36: orca can open a terminal, type into one, and bind a session to a run. So the guard
# reads what 'orca terminal create', 'split' and 'send' would run, the way it reads bash -c; only
# the coordinator types into another session's terminal; and a worker, or a session Orca cannot
# place, may run only the orca commands a worker needs.
WORKER_ORCA_READS=" worktree:list automations:list automations:show automations:runs automations:trigger-options terminal:list terminal:show terminal:read orchestration:task-list orchestration:worker-list orchestration:worker-show orchestration:dispatch-show orchestration:brief orchestration:inbox orchestration:run-current orchestration:run-show orchestration:run-list "
# WORKER_FROM_BAD: the --from that made orca_worker_allowed say no, so the refusal can say what to
# do instead; empty when --from was not the reason.
WORKER_FROM_BAD=""
orca_worker_allowed() {   # uses TA, the words after orca. 0 = a worker may run it.
  local g=${TA[0]-} s=${TA[1]-} w f h=${ORCA_TERMINAL_HANDLE:-} help=0
  WORKER_FROM_BAD=""
  [ "${#TA[@]}" -eq 0 ] && return 0
  orca_help_only; help=$?
  [ "$help" -eq 2 ] || return "$help"   # asks for help: allowed only as help alone
  [ "$g" = agent-context ] && return 0
  case "$WORKER_ORCA_READS" in *" $g:$s "*) return 0 ;; esac
  [ "$g" = orchestration ] || return 1
  case "$s" in ask|send|check|task-update) ;; *) return 1 ;; esac
  # ask, check, task-update --note and the worker_done or escalation send: only to its own run
  # and Dispatch, from its own terminal (the coordinator's decision under decision 32).
  for f in --to --run --pairing-code --on --on-client --chat --item --file --interrupt --payload --thread-id; do
    has_word "$f" && return 1
  done
  flag_values --environment; for w in "${OV[@]}"; do [ "$w" = local ] || return 1; done
  # --from only as its own terminal handle. Without --from Orca's CLI sends no sender and the host
  # names the caller (session 184), so a worker can always drop it.
  flag_values --from; for w in "${OV[@]}"; do { [ -n "$h" ] && [ "$w" = "$h" ]; } || { WORKER_FROM_BAD=$w; return 1; }; done
  case "$s" in
    ask) return 0 ;;
    check)   # its own mailbox only
      flag_values --terminal
      [ "${#OV[@]}" -eq 1 ] && [ -n "$h" ] && [ "${OV[0]}" = "$h" ] && return 0
      return 1 ;;
    task-update)   # a passive note on its own Dispatch only: no --status, --id or --result
      for f in --status --id --result --note-file; do has_word "$f" && return 1; done
      has_word --note && return 0
      return 1 ;;
  esac
  flag_values --type
  [ "${#OV[@]}" -eq 1 ] || return 1
  case "${OV[0]}" in worker_done|escalation) ;; *) return 1 ;; esac
  worker_state
  [ "$WORKER_STATE" = yes ] || return 1
  flag_values --dispatch-id; [ "${#OV[@]}" -eq 1 ] || return 1
  case "$MY_DISPATCHES" in *" ${OV[0]} "*) return 0 ;; esac
  return 1
}
rule_orca_commands() {
  tool_args orca || return 0
  local -a a nested
  local g s v t h=${ORCA_TERMINAL_HANDLE:-} lone=0
  a=("${TA[@]}"); g=${a[0]-}; s=${a[1]-}
  if [[ $g == -* || ( $g == terminal && $s == -* ) ]]; then
    local terminal_word=0 terminal_write=0
    for v in "${a[@]}"; do
      case "$v" in terminal) terminal_word=1 ;; create|split|send) terminal_write=1 ;; esac
    done
    if [ "$terminal_word" -eq 1 ] && [ "$terminal_write" -eq 1 ]; then
      refuse "Rule: the guard must read commands sent to another terminal (decisions 36 and 114). Flags before the Orca terminal subcommand can hide where it runs. Instead: write 'orca terminal <subcommand>' first, or use 'orca orchestration send' for an agent message."
      return 1
    fi
  fi
  nested=()
  case "$g $s" in
    "terminal create"|"terminal split") flag_values --command; nested=("${OV[@]}") ;;
    "terminal send") flag_values --text; nested=("${OV[@]}") ;;
  esac
  # KIT-104 (B1): orca is the first word of a command that is the whole command (see restart_claude_start).
  if [ "$DEPTH" -eq 0 ] && [ "${W[0]-}" = "$PROG" ]; then
    local chk=$CMD rest
    # KIT-136 (decision 100): the handover's --command holds a '&&' and may hold a quoted prompt.
    # When its text stands once, verbatim, in the whole command, it is set aside for this check
    # only; restart_claude_start reads it in full (handover_start_ok).
    if [ "$g $s" = "terminal create" ] && [ "${#nested[@]}" -eq 1 ] && handover_split "${nested[0]}"; then
      rest=${CMD//"${nested[0]}"/}
      [ $(( ${#CMD} - ${#rest} )) -eq "${#nested[0]}" ] && chk=${CMD/"${nested[0]}"/HANDOVER}
    fi
    lone=1; case "$chk" in *[';&|<>(){}$`*?[']*|*$'\n'*|*$'\r'*) lone=0 ;; esac
    # zsh's extended glob signs and a comment, as in lone_claude_start (fix round 2, QA note N6).
    case "$chk" in *[\^~#]*) lone=0 ;; esac
  fi
  for v in "${nested[@]}"; do
    if holds_code "$v"; then
      refuse "Rule: the guard reads what 'orca terminal' would run or type, the way it reads bash -c (decision 36). This one holds a variable or a command, so the guard cannot read it. Instead: write the command out in full."
      return 1
    fi
  done
  if [ "$g $s" = "terminal send" ]; then
    flag_values --terminal
    [ "${#OV[@]}" -gt 0 ] || OV=("$h")   # no --terminal: this session's own terminal
    for t in "${OV[@]}"; do
      if [ -z "$h" ] || [ "$t" != "$h" ]; then
        if ! is_coordinator; then
          refuse "Rule: only the coordinator types into another session's terminal (decisions 36 and 114). Terminal input can run commands outside the guard or join input already in the shell. Instead: send a message through 'orca orchestration send' or ask the coordinator to handle the terminal."
          return 1
        fi
      fi
    done
  fi
  TA=("${a[@]}")
  if ! orca_worker_allowed; then
    worker_state
    case "$WORKER_STATE" in
      no) ;;
      yes)
        local instead="ask your coordinator with 'orca orchestration ask'."
        # Session 184: when --from was the reason, ask would be refused the same way.
        [ -n "$WORKER_FROM_BAD" ] && instead="The supplied --from is not this session's terminal handle. Send the same 'orca $g $s' command again without --from: Orca fills in the sender. This goes for 'orchestration send' and 'orchestration ask' alike."
        refuse "Rule: a worker runs only the orca commands it needs (decision 36): 'orchestration ask', 'check' on its own terminal, 'task-update --note', the worker_done or escalation send to its own Dispatch, and commands that only read (--help, agent-context, worktree list, orchestration task-list, worker-list, worker-show, dispatch-show, brief, inbox, run-current, run-show and run-list, automations list and show, terminal list, show and read). This session runs in an Orca terminal, a supervised worker, so it may not run this Orca operation. Instead: $instead"
        return 1 ;;
      *)
        refuse "Rule: a worker runs only the orca commands it needs (decision 36). This session has an Orca terminal handle, but the guard could not ask Orca whether it is a worker (Orca not running, an answer it could not read, or a list too long to read), so it refuses this Orca operation. Instead: check that Orca is running ('orca orchestration worker-list --environment local --json'), then try again."
        return 1 ;;
    esac
  fi
  TA=("${a[@]}")
  rule_orca_binding || return 1
  [ "$g $s" = "terminal create" ] && [ "${#nested[@]}" -eq 1 ] || lone=0
  # KIT-136 (decision 100): a --command or --text that starts with the handover's bind runs in a
  # bound shell, outside Claude's guard. So it passes only as the handover itself: the whole
  # command, one 'orca terminal create', from the coordinator of that run, with one claude start
  # after the bind and nothing chained after it, whatever that start's flags (handover_text_ok).
  for v in "${nested[@]}"; do
    case "$v" in "orca orchestration run-use"*) ;; *) continue ;; esac
    if [ "$lone" -ne 1 ] || ! handover_split "$v" || ! handover_text_ok "$HANDOVER_REST"; then
      refuse "Rule: the coordinator's handover (decision 100) binds the new tab in its own shell, so its --command is only 'orca orchestration run-use --id <run> && <one claude start>', with nothing chained after the claude start, as the --command of an 'orca terminal create' that is the whole command. Anything else after the bind would run in a bound shell that no guard reads. Instead: write it as 'orca terminal create --worktree \"path:<repo>\" --title coordinator --json --command \"orca orchestration run-use --id <run> && claude ...\"', or leave the bind to {owner}."
      return 1
    fi
    if ! may_hand_over; then
      refuse "Rule: only the run's coordinator hands the run over (decision 100). Orca did not confirm this session is bound as that run's coordinator (decision 114). $ROUND_FIX"
      return 1
    fi
  done
  for v in "${nested[@]}"; do
    RESTART_OK=$lone; RESTART_CMD=$v
    check_nested "$v"
    RESTART_OK=0; RESTART_CMD=""
  done
  return 0
}

# KIT-11 (gap G31): who may make a session the run's coordinator. Binding ('orchestration
# run-use') is what lets a session merge and post the review comment, so a session that is not
# the coordinator may bind only when Orca itself shows it is a /coordinate round that a round
# automation started for that run (decision 114). It
# may not make or change such an automation either, or it could start its own "round". Every fact
# comes from Orca, never from a file an agent can write; the trusted names come from the owner's
# profile, which no worker touches.
ROUND_COMMANDS=" /coordinate /zeroe-agentic:coordinate "
# The first sentence is matched word for word by skills/coordinate/2026-12-06-test-coordinate.sh
# (guard G68), so decision 110's bot has a sentence of its own after it.
ROUND_MSG="Rule: only the coordinator, or a /coordinate round that the run's round automation started, may make a session the run's coordinator (KIT-11, decision 36). A bound session may merge and post the review comment."
ROUND_FIX="Instead: if this session should coordinate, {owner} binds it by typing '! orca orchestration run-use --id <run id>' in it; a round is started by the coordinator's round automation ('orca automations run <id>' from the coordinator's session)."

# orca_help_only, on TA (the words after orca), used by orca_worker_allowed and rule_orca_binding:
#   0 - it asks only for help: --help, and no other flag that could make it do something
#   1 - it asks for help but has another flag too
#   2 - it does not ask for help
# Only --help counts: Orca reads -h, like any word that does not start with --, as a command word.
# Through a wrapper (xargs above all) more words can follow, such as --help=false, so there --help
# never counts as help alone: it returns 1.
orca_help_only() {
  local w help=0
  for w in "${TA[@]}"; do case "$w" in --help) help=1 ;; esac; done
  [ "$help" -eq 1 ] || return 2
  if [ -n "$TA_VIA" ] || [ "$VIA_WRAPPED" -gt 0 ]; then return 1; fi
  for w in "${TA[@]}"; do case "$w" in --help) ;; -*) return 1 ;; esac; done
  return 0
}
is_coordinator() { worker_state; [ "$WORKER_STATE" = no ] || return 1; coordinator_state; [ "$COORD_STATE" = yes ]; }

# The orchestration commands that bind the caller to a run (run-use is read on its own, below).
BIND_COMMANDS=" run-create run coordinator-start worker-start "

rule_orca_binding() {   # uses TA, the words after orca
  # runuse: run-use anywhere. bindany: any binding command word anywhere, which counts only where
  # a flag stands before the command (elsewhere 'run' may be a flag's value, as in --subject run).
  local g=${TA[0]-} s=${TA[1]-} w="" runuse=0 bindany=0 auto=0
  # Literal group and subcommand words keep a direct read a read, even with dynamic filters.
  # A wrapper or a glob in the command word can change those positions, so inspect those below.
  if [ -z "$TA_VIA" ] && [ "$VIA_WRAPPED" -eq 0 ] && [ "$W_GROUP" -eq 0 ]; then
    case "$WORKER_ORCA_READS" in *" $g:$s "*) return 0 ;; esac
  fi
  for w in "${TA[@]}"; do
    case "$w" in
      run-use) runuse=1; bindany=1 ;;
      automations) auto=1 ;;
    esac
    case "$BIND_COMMANDS" in *" $w "*) bindany=1 ;; esac
  done
  w=""
  # A word the shell expands after the guard has read it ($S, $(...), a backtick, {a,b}, a glob)
  # can become the group, the command, an automation id or --help=false, just as a wrapper's
  # extra words can. A message's free text (a body, a subject, a question, a note) may hold such
  # signs, so its value is not counted, but only when 'orchestration' and a message command stand
  # typed in their usual places: an unquoted value split into words can then only lengthen that
  # command, never become the command (QA review 3: 'orca orchestration --objective=$S').
  local hidden=0 skip=0 free=0
  case "$g:$s" in orchestration:send|orchestration:ask|orchestration:task-update) free=1 ;; esac
  for w in "${TA[@]}"; do
    if [ "$skip" -eq 1 ]; then skip=0; continue; fi
    if [ "$free" -eq 1 ]; then
      case "$w" in
        --body|--subject|--question|--note) skip=1; continue ;;
        --body=*|--subject=*|--question=*|--note=*) continue ;;
      esac
    fi
    expands_later "$w" && { hidden=1; break; }
  done
  # The group and the command word must be plain, as gh's are (review 11: run-u#se, orca~x).
  for w in "$g" "$s"; do
    if [ -n "$w" ] && ! plain_word "$w"; then hidden=1; fi
  done
  # A glob group, r(un)-create or (run)-create, is cut at '(' so its words never reach TA; the
  # tokenizer flags it for the whole command instead (security reviews 4 and 5).
  [ "$CMD_GROUP" -eq 1 ] && hidden=1
  w=""
  [ "$hidden" -eq 0 ] && orca_help_only && return 0
  # Through a wrapper, xargs above all, more words can reach orca than the guard reads, and a
  # placeholder (xargs -I or -J, find -exec {}) can stand for, or inside, the group or the command.
  # So there, and when a word is expanded later (above), the guard keeps a list of what may pass,
  # not of what to refuse: only the four automation reads. Anything else only the coordinator may
  # run, the way G62's fast-forward is refused through a wrapper.
  if [ -n "$TA_VIA" ] || [ "$VIA_WRAPPED" -gt 0 ] || [ "$hidden" -eq 1 ]; then
    case "$g:$s" in
      automations:list|automations:show|automations:runs|automations:trigger-options) ;;
      *) w=wrapped ;;
    esac
    if [ "$w" = wrapped ]; then
      # A wrapper or expansion in a bind can change the run id after the guard checks it.
      # The coordinator's automation controls still accept a wrapper with fixed command words.
      case "$g:$s" in automations:create|automations:edit|automations:run|automations:remove|automations:cancel-run|automations:watch-pr|worktree:rm|worktree:remove|worktree:delete)
        [ "$runuse" -eq 0 ] && is_coordinator && return 0 ;;
        terminal:create|terminal:split|terminal:send)
          # rule_orca_commands reads the payload and checks the exact handover shape itself.
          [ -z "$TA_VIA" ] && [ "$VIA_WRAPPED" -eq 0 ] && is_coordinator && return 0 ;;
      esac
      if [ "$hidden" -eq 1 ] && [ -z "$TA_VIA" ] && [ "$VIA_WRAPPED" -eq 0 ]; then
        refuse "$ROUND_MSG The guard cannot read a word the shell changes after the guard reads it. Binding can change who may merge, so only the coordinator may run it with the action and run id written out. Instead: write the program and its command words out plainly, and type every word of the orca command out in full. $ROUND_FIX"
        return 1
      fi
      refuse "$ROUND_MSG This 'orca' command is reached through a wrapper, which can add words the guard does not read. Instead: type the orca command itself, with all its words. $ROUND_FIX"
      return 1
    fi
  fi
  # Orca reads its command words wherever they stand (a flag may come first, or between the
  # group and the command). The guard reads them only in their usual place, right after orca,
  # and refuses a binding or automation word it finds anywhere else.
  case "$g" in
    -*) if [ "$bindany" -eq 1 ] || [ "$auto" -eq 1 ]; then
          [ "$runuse" -eq 0 ] && is_coordinator && return 0
          refuse "$ROUND_MSG The guard reads 'orca' commands only with the command words first, as in 'orca orchestration run-use --id <run id>'. $ROUND_FIX"
          return 1
        fi
        return 0 ;;
    orchestration)
      case "$s" in
        run-use) rule_run_use; return $? ;;
        -*) [ "$runuse" -eq 1 ] && { rule_run_use; return $?; }
            [ "$bindany" -eq 1 ] || return 0 ;;
        *) case "$BIND_COMMANDS" in
             *" $s "*) ;;
             *) [ "$runuse" -eq 1 ] || return 0
                rule_run_use; return $? ;;   # run-use later on: refused unless the coordinator, as before
           esac ;;
      esac
      is_coordinator && return 0
      case "$s" in
        run-create|run|coordinator-start)
          refuse "$ROUND_MSG this 'orca orchestration' command creates a run and binds this session as its coordinator, so only the coordinator's session may run it (it is not, or Orca could not be asked). Instead: when there is no coordinator at all, {owner} creates the run by typing '! orca orchestration run-create ...' in the session that should coordinate." ;;
        worker-start)
          refuse "$ROUND_MSG 'orca orchestration worker-start' creates and binds a run when none is bound, so only the coordinator's session, already bound to its run, may start a worker (this session is not, or Orca could not be asked). Instead: ask the coordinator to start the worker. $ROUND_FIX" ;;
        *)
          refuse "$ROUND_MSG The guard reads a binding command (run-use, run-create, worker-start) only right after 'orca orchestration', directly in the subcommand position. $ROUND_FIX" ;;
      esac
      return 1 ;;
    automations)
      case "$s" in
        list|show|runs|trigger-options) return 0 ;;
      esac
      is_coordinator && return 0
      rule_round_automation; return $? ;;
  esac
  return 0
}

rule_run_use() {   # 'orca orchestration run-use': the round's bind (KIT-11)
  local h=${ORCA_TERMINAL_HANDLE:-} i=2 n=${#TA[@]} w run="" nid=0 from="" nfrom=0
  if [ "${TA[1]-}" != run-use ]; then
    refuse "$ROUND_MSG The guard reads 'run-use' only written as 'orca orchestration run-use --id <run id>'. $ROUND_FIX"
    return 1
  fi
  # Parsed by hand, not with flag_values: run-use must also refuse every flag it does not know,
  # and count how often --id and --from appear, which flag_values cannot.
  while [ "$i" -lt "$n" ]; do
    w=${TA[$i]}
    case "$w" in
      --id) run=${TA[$((i + 1))]-}; nid=$((nid + 1)); i=$((i + 2)); continue ;;
      --id=*) run=${w#*=}; nid=$((nid + 1)) ;;
      --from) from=${TA[$((i + 1))]-}; nfrom=$((nfrom + 1)); [ "$from" = "$h" ] || from="?"; i=$((i + 2)); continue ;;
      --from=*) from=${w#*=}; nfrom=$((nfrom + 1)); [ "$from" = "$h" ] || from="?" ;;
      --environment) [ "${TA[$((i + 1))]-}" = local ] || { refuse "$ROUND_MSG 'run-use' runs here only with --environment local. $ROUND_FIX"; return 1; }; i=$((i + 2)); continue ;;
      --environment=local|--json) ;;
      *) refuse "$ROUND_MSG 'run-use' runs here only as 'orca orchestration run-use --id <run id>', with --from its own terminal, --environment local or --json at most; an extra option is present (no --takeover-legacy, --retry-request or --pairing-code). $ROUND_FIX"
         return 1 ;;
    esac
    i=$((i + 1))
  done
  if [ "$nid" -ne 1 ] || ! [[ $run =~ ^run_[A-Za-z0-9_]+$ ]]; then
    refuse "$ROUND_MSG 'run-use' needs exactly one --id naming a run (run_ and letters or digits). $ROUND_FIX"
    return 1
  fi
  if [ "$nfrom" -gt 1 ]; then
    refuse "$ROUND_MSG 'run-use' takes --from at most once, naming this session's own terminal. $ROUND_FIX"
    return 1
  fi
  if [ "$from" = "?" ]; then
    refuse "$ROUND_MSG 'run-use --from' may name only this session's own terminal; it may not bind another one. $ROUND_FIX"
    return 1
  fi
  # A trusted bot can rebind to its own run only once Orca reports it as that run's coordinator.
  if is_coordinator && [ "$COORD_RUN" = "$run" ]; then return 0; fi
  if [ -z "$h" ]; then
    refuse "$ROUND_MSG This session has no Orca terminal handle, so Orca cannot show which automation started it. $ROUND_FIX"
    return 1
  fi
  worker_state
  if [ "$WORKER_STATE" != no ]; then
    refuse "$ROUND_MSG Orca does not show this session as a session that is not a worker (it is a worker, or Orca could not be asked). $ROUND_FIX"
    return 1
  fi
  if [ "$COORD_STATE" = yes ]; then
    refuse "$ROUND_MSG This session is the coordinator of a different run; it may bind again only to its own run. $ROUND_FIX"
    return 1
  fi
  round_proof "$run" "$h" && return 0
  refuse "$ROUND_MSG Orca does not show this session as a round of this run: $PROOF_WHY. $ROUND_FIX"
  return 1
}

# round_proof <run> <handle>: 0 when Orca shows that this terminal is the one the newest run of
# an automation opened, that run is still 'dispatched', and its automation's prompt is exactly
# '/coordinate <run>' (or '/zeroe-agentic:coordinate <run>'). Sets PROOF_WHY when it is not.
# Only the newest run counts ('automations runs --limit 1': with --limit, Orca prints newest
# first, per 'orca automations runs --help'), so an older run an Orca restart left stuck in
# 'dispatched' proves nothing.
round_proof() {
  local run=$1 h=$2 out pty ids a n=0
  PROOF_WHY="Orca could not be asked"
  find_orca || return 1
  out=$("$ORCA_BIN" terminal show --terminal "$h" --json 2>/dev/null) || return 1
  pty=$("$JQ" -r --arg h "$h" '
    if type == "object" and .ok == true and (.result.terminal | type) == "object" and .result.terminal.handle == $h
       and (.result.terminal.ptyId | type) == "string" and (.result.terminal.ptyId | length) > 0
    then .result.terminal.ptyId else "" end' <<<"$out" 2>/dev/null) || pty=""
  if [ -z "$pty" ]; then PROOF_WHY="Orca shows no terminal process for this session"; return 1; fi
  out=$("$ORCA_BIN" automations list --json 2>/dev/null) || return 1
  ids=$("$JQ" -r --arg r "$run" --arg cmds "$ROUND_COMMANDS" '
    if type == "object" and .ok == true and (.result.automations | type) == "array" then
      [.result.automations[] | select(type == "object" and (.prompt | type) == "string" and (.id | type) == "string")
       | select((.prompt | [splits("[ \t\r\n]+")] | map(select(length > 0))) as $p
                | ($p | length) == 2 and ($cmds | contains(" " + $p[0] + " ")) and $p[1] == $r)
       | .id] | join(" ")
    else "bad" end' <<<"$out" 2>/dev/null) || ids=bad
  if [ "$ids" = bad ]; then return 1; fi
  if [ -z "$ids" ]; then PROOF_WHY="no automation's prompt is '/coordinate <run id>'"; return 1; fi
  for a in $ids; do
    n=$((n + 1)); [ "$n" -le 5 ] || break
    [[ $a =~ ^[A-Za-z0-9_-]+$ ]] || continue
    out=$("$ORCA_BIN" automations runs --id "$a" --limit 1 --json 2>/dev/null) || continue
    if "$JQ" -e --arg a "$a" --arg p "$pty" '
         type == "object" and .ok == true and (.result.runs | type) == "array" and (.result.runs | length) > 0
         and (.result.runs[0] | type == "object" and .automationId == $a and .status == "dispatched" and .terminalPtyId == $p)' \
         <<<"$out" >/dev/null 2>&1; then
      return 0
    fi
  done
  PROOF_WHY="the newest run of a '/coordinate <run id>' automation is not a dispatched run that opened this terminal"
  return 1
}

# refuse_round_prompt, on TA: for 'automations create', 'edit' and 'watch-pr' by a session that is
# not the coordinator. Every word after the command counts, not only what follows --prompt, so a
# flag that eats '--prompt' as its value cannot hide a prompt: refuse a word that names coordinate
# (any case), holds a variable or a command, or is '-' (a prompt read from stdin).
refuse_round_prompt() {
  local v
  for v in "${TA[@]:2}"; do
    if holds_code "$v" || [ "$v" = - ] || [[ $(lower "$v") == *coordinate* ]]; then
      refuse "$ROUND_MSG Only the coordinator makes an automation whose prompt names coordinate, or one the guard cannot read (it reads every word of the command for this). $ROUND_FIX"
      return 1
    fi
  done
  return 0
}

# A session that is not the coordinator may not create, edit, run, remove or cancel a round
# automation: its terminal could then bind to the run.
rule_round_automation() {
  local s=${TA[1]-} out ids w
  case "$s" in
    create|edit|run|remove|cancel-run|watch-pr) ;;
    *) refuse "$ROUND_MSG The guard reads 'orca automations' only with its command right after it (create, edit, run, remove, cancel-run, watch-pr, or one that only reads), with no other word before the subcommand. $ROUND_FIX"
       return 1 ;;
  esac
  if [ "$s" = create ] || [ "$s" = edit ]; then
    # Orca runs --precheck as a shell command and passes --extra-agent-args to the agent it
    # starts, both outside this hook, so either could bind a terminal or merge unseen.
    for w in "${TA[@]:2}"; do
      case "$w" in --precheck|--precheck=*|--extra-agent-args|--extra-agent-args=*)
        refuse "$ROUND_MSG Only the coordinator gives an automation --precheck or --extra-agent-args: Orca runs them where the guard cannot see. $ROUND_FIX"
        return 1 ;;
      esac
    done
    if [ "$s" = create ] && ! has_word --prompt; then
      refuse "$ROUND_MSG The guard cannot read this automation's prompt; give it with --prompt. $ROUND_FIX"
      return 1
    fi
  fi
  # create, edit and watch-pr (a one-off automation with an optional --prompt) set a prompt.
  case "$s" in create|edit|watch-pr) refuse_round_prompt || return 1 ;; esac
  case "$s" in create|watch-pr) return 0 ;; esac
  # edit, run, remove, cancel-run: not on a round automation. Every word after the command
  # counts as a possible automation id, so a flag value cannot hide one.
  if ! find_orca || ! out=$("$ORCA_BIN" automations list --json 2>/dev/null); then
    refuse "$ROUND_MSG The guard could not ask Orca which automations are rounds, so it refuses this automation change. $ROUND_FIX"
    return 1
  fi
  ids=$("$JQ" -r --arg cmds "$ROUND_COMMANDS" '
    if type == "object" and .ok == true and (.result.automations | type) == "array" then
      [.result.automations[] | select(type == "object" and (.prompt | type) == "string" and (.id | type) == "string")
       | select((.prompt | [splits("[ \t\r\n]+")] | map(select(length > 0)) | .[0] // "") as $c | $cmds | contains(" " + $c + " "))
       | .id] | " " + join(" ") + " "
    else "bad" end' <<<"$out" 2>/dev/null) || ids=bad
  if [ "$ids" = bad ]; then
    refuse "$ROUND_MSG The guard could not read Orca's list of automations, so it refuses this automation change. $ROUND_FIX"
    return 1
  fi
  for w in "${TA[@]:2}"; do
    w=${w#*=}
    [ -n "$w" ] || continue
    case "$ids" in *" $w "*)
      refuse "$ROUND_MSG This automation starts /coordinate rounds, so only the coordinator may $s it. $ROUND_FIX"
      return 1 ;;
    esac
  done
  return 0
}

# Decision 36: no gh aliases, and no GraphQL query read from a file. Both hide the command from
# the guard, which reads only the command text. Agents do not need either.
rule_gh_hidden_commands() {
  tool_args gh || return 0
  parse_args " -R --repo " "${TA[@]}"
  if [ "${GP[0]-}" = alias ]; then
    case "${GP[1]-}" in
      set|import)
        refuse "Rule: agents do not make gh aliases (decision 36). An alias hides the real command from the guard. Instead: run the gh command itself."
        return 1 ;;
    esac
  fi
  [ "${GP[0]-}" = api ] || return 0
  parse_args "$GH_API_VALUE_FLAGS" "${TA[@]}"
  [ "${GP[1]-}" = graphql ] || return 0
  local msg="Rule: a GraphQL query is written out in the command, never read from a file (decision 36), so the guard can read it. Instead: pass it with -f query='...'."
  if has_flag --input; then refuse "$msg"; return 1; fi
  local j=0 n=${#TA[@]} w v
  while [ "$j" -lt "$n" ]; do
    w=${TA[$j]}; v=""
    case "$w" in
      -f|-F|--field|--raw-field) v=${TA[$((j + 1))]-}; j=$((j + 1)) ;;
      --field=*|--raw-field=*) v=${w#*=} ;;
      -f?*|-F?*) v=${w:2} ;;
      --input=*) refuse "$msg"; return 1 ;;
    esac
    case "$v" in
      *=@*) refuse "$msg"; return 1 ;;
    esac
    j=$((j + 1))
  done
  return 0
}

# This retired guard still refuses creation. Only a person may merge the release (decision 23).
rule_pr_into_prod() {
  tool_args gh || return 0
  parse_args " -R --repo " "${TA[@]}"
  [ "${GP[0]-}" = pr ] && [ "${GP[1]-}" = create ] || return 0
  parse_args " -a --assignee -b --body -F --body-file -B --base -H --head -l --label -m --milestone -p --project -r --reviewer -t --title -T --template -R --repo " "${TA[@]}"
  if [ "${GV_BASE#refs/heads/}" = prod ]; then
    refuse "Rule: never release to production (decision 23). A pull request into prod is the release request. Workers and coordinators may open or refresh one from main into prod. Only a person may merge it. This retired guard still refuses creation. Instead: open the pull request into main (the default) for ordinary changes."
    return 1
  fi
  # Session 43, security review 3 (B3): bash reads --base prod<1-2>/dev/null as prod and a redirection.
  case "$GV_BASE" in *['$`*?[{}<>']*)
    refuse "Rule: never release to production (decision 23). The base branch could change when the shell reads it, so it may be prod. Instead: write the base branch out, for example --base main."
    return 1 ;;
  esac
  return 0
}

# Decision 23: no deploy or release command. Preview deploys are allowed.
rule_release_commands() {
  local msg="Rule: never release to production (decision 23). A person releases. Instead: stop at the pull request, or use a preview that is not production."
  local script name api write

  if tool_args wrangler; then
    parse_args " -c --config -e --env --cwd --branch --project-name --commit-hash --commit-message --compatibility-date " "${TA[@]}"
    case "${GP[0]-}" in
      deploy|publish)
        if ! has_flag --dry-run; then refuse "$msg ('wrangler ${GP[0]}' puts code live)."; return 1; fi ;;
      pages)
        case "${GP[1]-}" in
          deploy|publish)
            if [ -z "$GV_BRANCH" ] || is_protected_branch "$GV_BRANCH"; then
              refuse "$msg ('wrangler pages ${GP[1]}' without --branch <a branch other than main or prod> is a production deploy). A preview is allowed: wrangler pages deploy <dir> --branch <feature-branch>."
              return 1
            fi ;;
        esac ;;
      versions)
        if [ "${GP[1]-}" = deploy ]; then refuse "$msg ('wrangler versions deploy' puts a version live; 'wrangler versions upload' is allowed)."; return 1; fi ;;
    esac
  fi

  if tool_args vercel; then
    parse_args " -t --token --scope -S --cwd -A --local-config --target " "${TA[@]}"
    if has_flag --prod || has_flag --production || [ "$GV_TARGET" = production ] || [ "${GP[0]-}" = promote ]; then
      refuse "$msg (vercel with --prod, --target production, or promote puts code live). A preview is allowed: vercel deploy, with no --prod."
      return 1
    fi
  fi

  if tool_args netlify; then
    parse_args " --site -s --dir -d --message -m --alias --auth -a --filter --functions -f --build-env " "${TA[@]}"
    if [ "${GP[0]-}" = deploy ] && { has_flag --prod || has_flag -p || has_flag --prod-if-unlocked; }; then
      refuse "$msg (netlify deploy --prod puts code live). A draft deploy is allowed: netlify deploy, with no --prod."
      return 1
    fi
  fi

  for name in fly flyctl; do
    if tool_args "$name"; then
      parse_args " -a --app -c --config -r --region -i --image " "${TA[@]}"
      if [ "${GP[0]-}" = deploy ]; then refuse "$msg ('$name deploy' puts code live)."; return 1; fi
    fi
  done

  for name in npm pnpm yarn bun; do
    if tool_args "$name"; then
      parse_args " -w --workspace --prefix -C --cwd --filter -F --registry --userconfig " "${TA[@]}"
      script=""
      case "${GP[0]-}" in
        run|run-script) script=${GP[1]-} ;;
        *) [ "$name" != npm ] && script=${GP[0]-} ;;   # yarn, pnpm and bun also run a script by its bare name
      esac
      case "$script" in
        deploy*|release*)
          refuse "$msg (the package command names a deploy or release script)."
          return 1 ;;
      esac
    fi
  done

  if tool_args gh; then
    # Session 43, security review 3 (B4): --json is a switch for 'gh workflow run' (inputs read from
    # standard input) and takes no value, so it is not on this list; before, it swallowed the name.
    parse_args " -R --repo -f --raw-field -F --field -r --ref " "${TA[@]}"
    # QA review 4 (N-a): gh reads an unknown flag between 'workflow' and 'run' as taking the next
    # word (gh workflow --json deploy.yml run), so the guard cannot place the name; refused.
    if [ "${GP[0]-}" = workflow ] && [ "${GP[1]-}" != run ]; then
      case " ${GP[*]:2} " in *" run "*)
        refuse "$msg (this workflow command puts a word between 'workflow' and 'run', so the guard cannot tell which workflow it starts; write gh workflow run <file name>)."
        return 1 ;;
      esac
    fi
    if [ "${GP[0]-}" = workflow ] && [ "${GP[1]-}" = run ]; then
      workflow_name_why "${GP[2]-}"
      if [ -n "$WF_WHY" ]; then refuse "$msg ('gh workflow run' $WF_WHY)."; return 1; fi
    fi
    if [ "${GP[0]-}" = release ] && [ "${GP[1]-}" = create ]; then
      refuse "$msg ('gh release create' publishes a release)."
      return 1
    fi
    # KIT-184 (session 43, security review 3, N3): 'gh run rerun' runs an earlier workflow run again.
    # It names the run only by its number (or a job by its number with --job, or none, and gh offers
    # a list), and the guard makes no network call to look a run up, so it cannot tell a deploy run
    # from a CI run; re-running a deploy run puts code live. No form's words prove it is not a deploy
    # (--failed, --debug and --job only choose which jobs of that run go again), so every form is
    # refused (session 132). As for 'gh workflow run' above, a word between 'run' and 'rerun' may be
    # an unknown flag's value, so 'rerun' anywhere after a command word gh run does not have is refused.
    if [ "${GP[0]-}" = run ]; then
      case "${GP[1]-}" in
        rerun) refuse "$RERUN_MSG"; return 1 ;;
        list|ls|view|watch|download|cancel|delete) ;;
        *) case " ${GP[*]:2} " in *" rerun "*) refuse "$RERUN_MSG"; return 1 ;; esac ;;
      esac
    fi
  fi
  # KIT-184: the same re-run through GitHub's API: actions/runs/<id>/rerun, .../rerun-failed-jobs and
  # actions/jobs/<id>/rerun, and the check re-request (check-suites/<id>/rerequest, check-runs/<id>/
  # rerequest, GraphQL's rerequestCheckSuite), which can start the workflows of that run again. Each
  # takes only POST, so a call that names one is refused whatever its method, and the whole command
  # is searched, so an address kept in a variable is caught too (as rule_api_merge does).
  # Session 136 (session 132's new-1): the API calls that start or approve a deploy are refused
  # too, but only when the call writes, since these addresses also have reads (deploy_api_why).
  api=0; write=0
  if tool_args gh; then
    parse_args "$GH_API_VALUE_FLAGS" "${TA[@]}"
    if [ "${GP[0]-}" = api ]; then
      api=1
      if gh_api_writes; then write=1; fi
    fi
  elif web_tool; then
    api=1
    if web_writes; then write=1; fi
  fi
  if [ "$api" -eq 1 ]; then
    if cmd_has "$RERUN_ENDPOINTS"; then refuse "$RERUN_MSG"; return 1; fi
    deploy_api_why "$write"
    if [ -n "$DA_WHY" ]; then refuse "$DEPLOY_API_MSG $DA_WHY. $DEPLOY_API_FIX"; return 1; fi
  fi
  return 0
}
RERUN_MSG="Rule: never release to production (decision 23). Re-running an earlier GitHub Actions run (gh run rerun, or its API: actions/runs/<id>/rerun, rerun-failed-jobs, actions/jobs/<id>/rerun, a check re-request) names the run only by its number, so the guard cannot tell whether it is a deploy run, and re-running a deploy run puts code live. Instead: to run CI again, push a new commit to your own branch; for any other re-run, ask {owner}. gh run view, list, watch and download stay allowed."
# Where a GitHub API address ends: a slash, a query, a fragment, a space, a quote, or the end of the
# text. One place for it, so every address pattern below ends the same way (session 136).
API_END='([/?#[:space:]"'"'"']|$)'
RERUN_ENDPOINTS="actions/(runs/[^/[:space:]]+/(rerun|rerun-failed-jobs)|jobs/[^/[:space:]]+/rerun)$API_END|check-(suites|runs)/[^/[:space:]]+/rerequest$API_END|rerequestCheckSuite([^A-Za-z0-9_]|$)"

# Session 43 and session 136: the name rule for a workflow started by its name, with
# 'gh workflow run <name>' or its API, actions/workflows/<name>/dispatches. Sets WF_WHY to why the
# name may be the deploy workflow, or to "" when it plainly is not. A name that says deploy,
# release or prod is refused; so is one given by its number (gh reads +7 as 7 too), by a word the
# guard cannot read ($[1], $W, a glob, a %-escape, . or ..), or none (gh then offers a list).
workflow_name_why() {
  local name
  name=$(lower "$1"); WF_WHY=""
  case "$name" in
    *deploy*|*release*|*prod*) WF_WHY="starts a workflow whose name says deploy, release or prod" ;;
    "") WF_WHY="names no workflow the guard can read, so it may start the deploy workflow; name it by its file name" ;;
    *['$`*?[{~%\']*|.|..) WF_WHY="names the workflow by a word the guard cannot read, so it may be the deploy workflow; name it by its file name" ;;
    *[!0-9+]*) ;;
    *) WF_WHY="names the workflow by its number, so the guard cannot tell whether it deploys; name it by its file name" ;;
  esac
}

# Does this curl, wget, httpie or xh call write? Needs WEB_TOOL and TA from web_tool. curl as
# curl_writes reads it. wget writes with a body (--post-data, --post-file, --body-data,
# --body-file) or a --method other than GET or HEAD. httpie and xh send POST when data items follow
# the address, which the guard does not read, so they count as a read only when their method word
# is plainly GET or HEAD (session 136). It reads the same WGET_VALUE_FLAGS and HTTPIE_VALUE_FLAGS
# as rule_hidden_addresses, defined once above it.
web_writes() {
  local m
  case "$WEB_TOOL" in
    curl) parse_args "$CURL_VALUE_FLAGS" "${TA[@]}"; curl_writes; return ;;
    wget)
      parse_args "$WGET_VALUE_FLAGS" "${TA[@]}"
      m=$(printf '%s' "$GV_METHOD" | tr '[:lower:]' '[:upper:]')
      case "$m" in
        GET|HEAD) return 1 ;;
        "") if has_flag --post-data || has_flag --post-file || has_flag --body-data || has_flag --body-file; then return 0; fi; return 1 ;;
      esac
      return 0 ;;
  esac
  parse_args "$HTTPIE_VALUE_FLAGS" "${TA[@]}"
  m=$(printf '%s' "${GP[0]-}" | tr '[:lower:]' '[:upper:]')
  case "$m" in GET|HEAD) return 1 ;; esac
  return 0
}

# Session 136 (session 132's new-1): GitHub API calls that start or approve a deploy. Decision 23
# keeps a release with a person, and these do the same work as a deploy command:
#   repos/<o>/<r>/actions/workflows/<id or file>/dispatches  starts a workflow (gh workflow run's
#     API); allowed only for a file name workflow_name_why passes, as for gh workflow run.
#   repos/<o>/<r>/dispatches  repository_dispatch, which starts any workflow listening for it;
#     the guard cannot tell which, so it is refused, as is any other '/dispatches' address left
#     once the readable workflow dispatches are taken out (curl folds ci.yml/../deploy.yml).
#   repos/<o>/<r>/deployments, and every address under it (a deployment's statuses, a delete):
#     a new deployment or status is what a deploy workflow acts on.
#   repos/<o>/<r>/actions/runs/<id>/pending_deployments and .../deployment_protection_rule:
#     they approve (or reject) a deploy waiting for a reviewer or a protection rule.
#   GraphQL createDeployment, createDeploymentStatus and approveDeployments, the same through
#     GraphQL. GraphQL has no mutation for a workflow or repository dispatch (GitHub's public
#     schema, docs.github.com/public/fpt/schema.docs.graphql, read 13 Dec 2026).
# The REST addresses are refused only when $1 is 1 (the call writes): their GET reads (list
# deployments, the pending deployments of a run) stay allowed. As for the re-run, the whole command
# is searched, lower-cased, so an address kept in a variable, or written in capitals, is caught.
# Sets DA_WHY to the reason, or "".
DEPLOY_MUTATIONS='(createdeployment|createdeploymentstatus|approvedeployments)([^a-z0-9_]|$)'
DEPLOY_API_MSG="Rule: never release to production (decision 23). This GitHub API call may start or approve a deploy:"
DEPLOY_API_FIX="A person releases. Instead: stop at the pull request; to run a workflow that does not deploy, name its file (gh workflow run ci.yml, or actions/workflows/ci.yml/dispatches); reading deployments with GET stays allowed; ask {owner} for anything else."
deploy_api_why() {
  local text rest name re
  DA_WHY=""
  text=$(printf '%s\n%s' "$CMD" "$CMD_WORDS" | tr '[:upper:]' '[:lower:]')
  if printf '%s' "$text" | grep -Eq "$DEPLOY_MUTATIONS"; then
    DA_WHY="it uses a GraphQL mutation that creates a deployment or its status, or approves a waiting deploy (createDeployment, createDeploymentStatus, approveDeployments)"
    return 0
  fi
  [ "${1-0}" = 1 ] || return 0
  if printf '%s' "$text" | grep -Eq "/deployments$API_END"; then
    DA_WHY="it writes to a deployments address (repos/<o>/<r>/deployments, or a deployment's statuses), and a deploy workflow acts on a new deployment"
    return 0
  fi
  if printf '%s' "$text" | grep -Eq "/(pending_deployments|deployment_protection_rule)$API_END"; then
    DA_WHY="it approves or rejects a deploy waiting for a reviewer (actions/runs/<id>/pending_deployments or deployment_protection_rule)"
    return 0
  fi
  re="actions/workflows/([^/[:space:]?#\"']+)/dispatches$API_END"
  rest=$text
  while [[ $rest =~ $re ]]; do
    name=${BASH_REMATCH[1]}
    workflow_name_why "$name"
    if [ -n "$WF_WHY" ]; then DA_WHY="'actions/workflows/<workflow>/dispatches' $WF_WHY"; return 0; fi
    rest=${rest/"${BASH_REMATCH[0]}"/ }
  done
  re="/dispatches$API_END"
  if [[ $rest =~ $re ]]; then
    DA_WHY="it sends a dispatch the guard cannot tie to one workflow file it can read (repository_dispatch at repos/<o>/<r>/dispatches starts any workflow listening for it), so it may start the deploy workflow"
  fi
  return 0
}

# CLAUDE.md safety rules: never turn off sleep. These Macs get carried in a bag.
rule_disable_sleep() {
  tool_args pmset || return 0
  local i=0 n=${#TA[@]}
  while [ "$i" -lt "$n" ]; do
    if [ "${TA[$i]}" = disablesleep ]; then
      if [ "${TA[$((i + 1))]-}" != 0 ]; then
        refuse "Rule: never run 'pmset disablesleep 1' (CLAUDE.md safety rules). These Macs get carried in a bag and would overheat. Instead: leave sleep settings alone and tell {owner} if a long job needs the Mac awake."
        return 1
      fi
    fi
    i=$((i + 1))
  done
  return 0
}

# CLAUDE.md safety rules and decision 23: only a person changes a real database, so no 'wrangler d1' against a remote one.
rule_remote_database() {
  local name script
  if tool_args wrangler; then
    parse_args " -c --config -e --env --cwd --command --file --output --persist-to --location --jurisdiction --table --batch-size " "${TA[@]}"
    if [ "${GP[0]-}" = d1 ]; then
      case "${GP[1]-}" in
        create|delete)
          refuse "Rule: only a person changes a real database (CLAUDE.md safety rules, decision 23). this Wrangler D1 command creates or deletes a real D1 database. Instead: stop at the pull request and tell {owner} what database change is needed; they run it."
          return 1 ;;
      esac
      if has_flag --remote; then
        refuse "Rule: only a person changes a real database (CLAUDE.md safety rules, decision 23). this remote Wrangler D1 command acts on the live database. Instead: test with --local, put the migration in the pull request, and tell {owner} it is ready; they apply it. 'wrangler d1 list' and 'wrangler d1 info' are allowed."
        return 1
      fi
    fi
  fi

  for name in npm pnpm yarn bun; do
    if tool_args "$name"; then
      parse_args " -w --workspace --prefix -C --cwd --filter -F --registry --userconfig " "${TA[@]}"
      script=""
      case "${GP[0]-}" in
        run|run-script) script=${GP[1]-} ;;
        *) [ "$name" != npm ] && script=${GP[0]-} ;;   # yarn, pnpm and bun also run a script by its bare name
      esac
      case "$(lower "$script")" in
        *remote*|*prod*)
          refuse "Rule: only a person changes a real database or releases (CLAUDE.md safety rules, decision 23). the package script has remote or prod in its name, so it is taken to act on a live system. Instead: run the local version of the script, and tell {owner} what needs to run for real; they run it."
          return 1 ;;
      esac
    fi
  done
  return 0
}

# Decision 23: publishing a package puts code live, and a person releases. A dry run is allowed.
rule_publish_package() {
  local name live w
  for name in npm pnpm yarn bun; do
    if tool_args "$name"; then
      parse_args " -w --workspace --prefix -C --cwd --filter -F --registry --userconfig --tag --access --otp --publish-branch --provenance-file " "${TA[@]}"
      if [ "${GP[0]-}" = publish ] || { [ "$name" = yarn ] && [ "${GP[0]-}" = npm ] && [ "${GP[1]-}" = publish ]; }; then
        live=1
        has_flag --dry-run && live=0
        for w in "${TA[@]}"; do case "$w" in --dry-run=false|--dry-run=0|--dry-run=no) live=1 ;; esac; done   # --dry-run=false is a real publish
        if [ "$live" -eq 1 ]; then
          refuse "Rule: never release to production (decision 23). '$name publish' puts a package live, and a person releases. Instead: check it with '$name publish --dry-run', stop at the pull request, and tell {owner} it is ready to publish."
          return 1
        fi
      fi
    fi
  done
  return 0
}

# Decisions 21 and 23: no writes to a repo's files or branches through GitHub's API (a merge is rule_api_merge's job).
# Changes reach GitHub as a pushed branch and a pull request.
rule_github_api_writes() {
  local endpoint="" text="" write=0 u
  local msg="Rule: nothing reaches main except through a pull request (decisions 21 and 23). A write to a repo's files or branches through GitHub's API skips that. Instead: commit on a branch, push it with git (git push -u origin <branch>), and open a pull request."
  if tool_args gh; then
    parse_args "$GH_API_VALUE_FLAGS" "${TA[@]}"
    [ "${GP[0]-}" = api ] || return 0
    endpoint=${GP[1]-}
    gh_api_writes && write=1
    if [ "$endpoint" = graphql ]; then
      text="${W[*]}"
      if printf '%s' "$text" | grep -Eq '(createCommitOnBranch|updateRefs?|createRef|deleteRef)([^A-Za-z0-9_]|$)'; then
        refuse "$msg (This GraphQL mutation writes commits or branches.)"
        return 1
      fi
      return 0
    fi
    if [ "$write" -eq 1 ] && printf '%s' "$endpoint" | grep -Eq '(^|/)(repos/[^/]+/[^/]+|repositories/[0-9]+)/(contents|git/refs)([/?#]|$)'; then
      refuse "$msg ('gh api' with a write method or fields.)"
      return 1
    fi
    return 0
  fi

  if tool_args curl; then
    parse_args "$CURL_VALUE_FLAGS" "${TA[@]}"
    curl_writes || return 0
    for u in "${W[@]}"; do
      if printf '%s' "$u" | grep -Eq 'api\.github\.com/(repos/[^/]+/[^/]+|repositories/[0-9]+)/(contents|git/refs)([/?#]|$)'; then
        refuse "$msg ('curl' with a write method or data.)"
        return 1
      fi
    done
  fi
  return 0
}

# "Lock prod on GitHub", Part 1: the ruleset and branch protection are the lock a person sets, so
# an agent never changes or deletes them. The plain forms only: 'gh api' or curl with a write
# method or fields on repos/<o>/<r>/rulesets, orgs/<o>/rulesets or repos/<o>/<r>/branches/<b>/protection.
# Reading them stays allowed (decision 46: it stops honest mistakes, not a determined agent).
RULESET_ENDPOINT='(^|/)((repos/[^/]+/[^/]+|repositories/[0-9]+|orgs/[^/]+)/rulesets|(repos/[^/]+/[^/]+|repositories/[0-9]+)/branches/.+/protection)([/?#]|$)'
rule_ruleset_writes() {
  local u msg="Rule: a ruleset or branch protection is the lock on prod that {owner} sets on GitHub (plan task \"Lock prod on GitHub\"); agents read it, never change or delete it. Instead: tell {owner} what should change; they change it in the repo's Settings, then Rules."
  if tool_args gh; then
    parse_args "$GH_API_VALUE_FLAGS" "${TA[@]}"
    [ "${GP[0]-}" = api ] || return 0
    if gh_api_writes && printf '%s' "${GP[1]-}" | grep -Eq "$RULESET_ENDPOINT"; then
      refuse "$msg ('gh api' with a write method or fields.)"
      return 1
    fi
    return 0
  fi
  if tool_args curl; then
    parse_args "$CURL_VALUE_FLAGS" "${TA[@]}"
    curl_writes || return 0
    for u in "${W[@]}"; do
      if printf '%s' "$u" | grep -Eq "api\\.github\\.com/${RULESET_ENDPOINT#'(^|/)'}"; then
        refuse "$msg ('curl' with a write method or data.)"
        return 1
      fi
    done
  fi
  return 0
}

# Decision 101 (KIT-189): an agent's browser is a headless one with its own empty profile, never a
# person's real browser. The plain forms: a word naming a real browser's profile folder (Chrome,
# Chromium, Brave, Edge, Arc, Comet, Aside, or gstack's headed profile that holds copied logins),
# attaching to a running browser (--remote-debugging-port or -pipe, remote-debugging://,
# --cdp-endpoint), importing cookies (gstack's cookie-import, cookie-import-browser,
# setup-browser-cookies), a /pair-agent tunnel (pair-agent, ngrok, 'browse tunnel'), and gstack's
# headed modes ('browse connect' or 'handoff'). git and gh are skipped, so a commit message or a
# pull request text may name them.
REAL_BROWSER_PROFILE='(Library/Application Support/(Google/Chrome|Chromium|BraveSoftware|Microsoft Edge|Arc|Comet|Aside)|\.config/(google-chrome|chromium|BraveSoftware|microsoft-edge)|\.gstack/chromium-profile)'
rule_real_browser() {
  local w msg="Rule: an agent's browser is gstack's headless one with its own empty profile, opened only on the app under test (decision 101). Never a person's real browser, its profile or cookies, and no /pair-agent tunnel."
  tool_args git && return 0
  tool_args gh && return 0
  tool_args '//none//'
  case "${PROG##*/}" in cat|head|tail|grep|egrep|fgrep|rg|stat|ls|file|printf|echo) return 0 ;; esac
  if tool_args ngrok; then
    refuse "$msg 'ngrok' opens a tunnel to this Mac. Instead: test on localhost or the pull request's preview."
    return 1
  fi
  if tool_args browse && { [ "${TA[0]-}" = tunnel ] || [ "${TA[0]-}" = connect ] || [ "${TA[0]-}" = handoff ] || [ "${TA[0]-}" = pair-agent ]; }; then
    refuse "$msg 'browse ${TA[0]}' opens a headed browser or a tunnel. Instead: use the headless commands (goto, click, snapshot, screenshot)."
    return 1
  fi
  for w in "${W[@]}"; do
    if printf '%s' "$w" | grep -Eq "$REAL_BROWSER_PROFILE"; then
      refuse "$msg A word names a real browser's profile folder. Instead: let the headless browser make its own empty profile."
      return 1
    fi
    case "$w" in
      --remote-debugging-port|--remote-debugging-port=*|--remote-debugging-pipe|--remote-debugging-pipe=*|*remote-debugging://*|--cdp-endpoint|--cdp-endpoint=*)
        refuse "$msg This option attaches to a running browser. Instead: start the headless browser on its own."
        return 1 ;;
      cookie-import|cookie-import-browser|setup-browser-cookies|/setup-browser-cookies)
        refuse "$msg This option copies a person's cookies in. Instead: sign in with a test account from the project's seed data."
        return 1 ;;
      pair-agent|/pair-agent)
        refuse "$msg '/pair-agent' shares the browser over a tunnel. Instead: test on localhost or the pull request's preview."
        return 1 ;;
    esac
  done
  return 0
}

# Review 11: a shell reads only a script the guard can show. It is allowed -c '<script>' (fish also
# --command, --command=, and -C or --init-command, which run before the script), read here like any
# command, or a script file by a path the guard can read that is not under /dev or /proc. Anything
# else is refused: a script from standard input (a pipe, <<<, a heredoc, a < redirect, -s, no
# script word), zsh's shinstdin option (-o shinstdin, --shin-stdin, in any case and with any _ or
# -), bash's --rcfile and --init-file (read even with -i -c, so refused always), an option the guard
# cannot read, and a script word it cannot read (a $, a glob, a zsh =(...) or a ( ) group). The
# same holds for source and '.', whose first word is the file. The word after a bare redirection
# such as '<' is its target, not a script (RED_TARGETS, from check_command). 'command -v bash'
# only looks the shell up.
SH_SCRIPT=""; SH_INIT=""
# bash's long options (its long_args table; /bin/bash 3.2 on these Macs also has debug and
# protected, bash 5 adds pretty-print). /bin/sh on macOS is bash.
BASH_LONG_OPTS="debug debugger dump-po-strings dump-strings help init-file login noediting noprofile norc posix pretty-print protected rcfile restricted verbose version wordexp"
shell_opt_name() { lower "$1" | tr -d '_+-'; }   # an option name as zsh compares it: shin_stdin = SHINSTDIN
# shell_path_unsafe, $1 = a script path (plain). 0 when it is, or may be, under /dev or /proc: after
# ~/ and the folder the command runs in, // /./ and .. are collapsed, and a folder or the file
# itself that is a link is followed by the system (cd -P) or refused (a link at the end).
shell_path_unsafe() {
  local p=$1 part norm phys lp
  local -a parts kept
  # Session 43 (KIT-134): a last part that names an open file (stdin, stdout, stderr, tty, a
  # number) or a path through an fd folder is refused wherever the folder is: a link, a cd the
  # guard misreads (source ./cd-dev.sh) or a case it does not fold (/DEV/fd/0) can put it under
  # /dev, and a script by that name is rarely real.
  lp=$(lower "$p")
  case "/$lp" in */stdin|*/stdout|*/stderr|*/tty*|*/pty*|*/console|*/fd/*|*/fd) return 0 ;; esac
  case "${lp##*/}" in *[!0-9]*) ;; *) return 0 ;; esac
  case "$p" in '~/'*) p=${HOME:-}/${p#'~/'} ;; esac
  case "$p" in
    /*) ;;
    *) if [ "$CURDIR_OK" -eq 1 ] && [ "$FOLDER_MOVED" -eq 0 ]; then
         # Round 6: after the one plain cd the shell is in the starting folder or in that one.
         if [ -n "$PLAIN_CD_DIR" ]; then
           shell_path_unsafe "$ORIG_DIR/$p" && return 0
           shell_path_unsafe "$PLAIN_CD_DIR/$p" && return 0
         fi
         p=$CURDIR/$p
       else return 0   # the folder is unknown (cd $X, cd /de?) or may have changed: it may be /dev (reviews 12, 13)
       fi ;;
  esac
  IFS=/ read -r -a parts <<<"$p"
  kept=()
  for part in "${parts[@]}"; do
    case "$part" in
      ""|.) ;;
      ..) [ "${#kept[@]}" -gt 0 ] && unset "kept[$((${#kept[@]} - 1))]"; kept=("${kept[@]}") ;;
      *) kept+=("$part") ;;
    esac
  done
  norm=$(IFS=/; printf '/%s' "${kept[*]}")
  # Session 43: macOS folder names ignore case (/DEV/fd is /dev/fd), so the compare does too.
  case "$(lower "$norm")/" in /dev/*|/proc/*|/private/dev/*) return 0 ;; esac
  phys=$(cd -P "${norm%/*}/" 2>/dev/null && pwd -P) || phys=""
  case "$(lower "$phys")/" in /dev/*|/proc/*|/private/dev/*) return 0 ;; esac
  # Session 43 (S5): the system follows a link before it reads a .. after it (fdlink/.. is /dev
  # when fdlink is /dev/fd), so the folder as written is resolved too, before .. is collapsed.
  phys=$(cd -P "${p%/*}/" 2>/dev/null && pwd -P) || phys=""
  case "$(lower "$phys")/" in /dev/*|/proc/*|/private/dev/*) return 0 ;; esac
  [ -L "$norm" ] && return 0
  return 1
}
# shell_path_word, $1 = a script word, $2 = what reads it. 0 when the guard can read it as a path
# that is not standard input; otherwise sets SH_WHY.
SH_WHY=""
shell_path_word() {
  local w=$1 b=${1#'~/'}
  SH_WHY=""
  case "$w" in =*) SH_WHY="'$w' is a zsh =name or =(...) the shell makes later"; return 1 ;; esac
  case "$b" in ""|*[!A-Za-z0-9_./:@+,%=\ -]*) SH_WHY="the guard cannot read the script word '$w' (a variable, a command, a glob or a zsh ~name)"; return 1 ;; esac
  case "$w" in /*|'~/'*) ;; *)
    if [ "$FOLDER_MOVED" -eq 1 ] || [ "$W_OPTCD" -eq 1 ] || [ "$OPTCD_OUTER" -gt 0 ]; then
      SH_WHY="'$w' is a path relative to a folder this command changes (cd, pushd, popd), which the guard does not follow exactly, so it may be /dev/stdin"; return 1
    fi ;;
  esac
  if shell_path_unsafe "$w"; then SH_WHY="'$w' is, or may be, under /dev or /proc, which is standard input or another open file"; return 1; fi
  # A path with no / is looked up on PATH when it is not in the folder (bash, and . or source), so
  # a PATH set in the same command could make it /dev/stdin.
  case "$w" in */*) ;; *)
    if printf '%s' "$CMD_WORDS" | grep -iq 'path'; then   # PATH=, path[1]=, ${PATH::=...} (review 12)
      SH_WHY="'$w' has no / and this command sets PATH, where the shell would look for it"; return 1
    fi ;;
  esac
  return 0
}
# home_set (session 43, A1): 0 when the line names HOME other than as a read ($HOME, ${HOME}), so
# it may set it (HOME=/dev, export HOME, read HOME, for HOME in).
home_set() {
  local c=" $CMD_WORDS "
  c=${c//'${HOME}'/}; c=${c//'$HOME'/}
  [[ $c =~ [^A-Za-z0-9_]HOME([^A-Za-z0-9_]|$) ]]
}
shell_script() {   # $1 = source for source and '.', else the shell's name
  local i n=${#TA[@]} off=$((${#W[@]} - ${#TA[@]})) w opts=1 skipv="" stdin=0 cflag=0 kind=$1 last=$((${#W[@]} - 1)) why="" sw=-1 lead=1 lname
  SH_SCRIPT=""; SH_INIT=""
  case "${W[0]-} ${W[1]-}" in "command -v"|"command -V") return 0 ;; esac
  # Session 43 (A8c, deliberate): a shell given only --version or --help prints and exits; it reads
  # no commands.
  if [ "$kind" != source ] && [ "$n" -gt 0 ]; then
    for ((i = 0; i < n; i++)); do case "${TA[$i]}" in --version|--help) ;; *) break ;; esac; done
    [ "$i" -eq "$n" ] && return 0
  fi
  [ "$kind" = source ] && opts=0
  for ((i = 0; i < n; i++)); do
    case "$RED_TARGETS" in *" $((off + i)) "*) continue ;; esac
    w=${TA[$i]}
    if [ -n "$skipv" ]; then
      case "$skipv" in
        init) [ -n "$SH_INIT" ] && why="fish is given more than one start-up command"; SH_INIT=$w ;;
        *) case "$(shell_opt_name "$w")" in *shinstdin*) why="the option value makes the shell read standard input" ;; esac
           plain_word "$w" || why="the guard cannot read the option value" ;;
      esac
      skipv=""; [ -n "$why" ] && break; continue
    fi
    if [ "$kind" = source ] && [ "$sw" -lt 0 ]; then
      case "$w" in
        --) [ "$i" -eq 0 ] && continue ;;
        -*) why="the guard does not read options of source or '.'"; break ;;   # bash 5.3's source -p <path>
      esac
    fi
    if [ "$opts" -eq 1 ]; then
      case "$w" in
        -|--|+) opts=0; continue ;;
        -*|+*)
          case "$(shell_opt_name "$w")" in *shinstdin*) why="the option makes the shell read standard input"; break ;; esac
          if [ "$kind" = bash ] || [ "$kind" = sh ]; then
            # Review 13: bash reads -login as --login (one dash or two), but only before its first
            # short option; after one it reads the same word as letters (-l, then -o taking the
            # next word). So a long name is read as that option in the leading run, never as
            # letters, and refused anywhere later. rcfile and init-file are refused in any spelling.
            lname=$w
            case "$lname" in --?*) lname=${lname#--} ;; -?*) lname=${lname#-} ;; *) lname="" ;; esac
            case "$(lower "$lname")" in rcfile*|init-file*|initfile*)
              why="the option reads a start-up file, which may be standard input"; break ;;
            esac
            case " $BASH_LONG_OPTS " in *" $lname "*)
              [ "$lead" -eq 1 ] && continue
              why="bash reads the option after another option as short flags, so the guard cannot tell what it runs"; break ;;
            esac
            lead=0
          fi
          case "$kind:$w" in
            *:--rcfile*|*:--init-file*) why="the option reads a start-up file, which may be standard input"; break ;;
            fish:--command) cflag=1; continue ;;
            fish:--command=*) SH_SCRIPT=${w#*=}; cflag=2; continue ;;
            fish:--init-command) skipv=init; continue ;;
            fish:--init-command=*) [ -n "$SH_INIT" ] && { why="fish is given more than one start-up command"; break; }; SH_INIT=${w#*=}; continue ;;
            fish:--*=*) continue ;;
            # Session 43 (S7): fish's long options that take the next word as their value, and the
            # ones that take none. Any other long option is one the guard cannot place.
            fish:--profile|fish:--profile-startup|fish:--debug-output|fish:--debug|fish:--features) skipv=v; continue ;;
            fish:--interactive|fish:--login|fish:--no-execute|fish:--private|fish:--no-config|fish:--print-rusage-self|fish:--print-debug-categories|fish:--version|fish:--help) continue ;;
            fish:--*) why="the guard does not know the fish option, so it cannot tell whether it takes a value"; break ;;
            *:--emulate) skipv=v; continue ;;
          esac
          case "$w" in *[!A-Za-z0-9_+-]*) why="the guard cannot read the option"; break ;; esac
          case "$w" in --*) continue ;; esac
          case "$w" in -*c*) cflag=1 ;; esac
          case "${w:1}" in *s*) stdin=1 ;; esac
          if [ "$kind" = fish ]; then
            case "${w:1}" in *C*) skipv=init ;; *[dofpD]*) skipv=v ;; esac
          else
            case "${w:1}" in *[oOR]*) skipv=v ;; esac
          fi
          continue ;;
      esac
    fi
    sw=$((off + i))
    if [ "$cflag" -eq 1 ]; then
      SH_SCRIPT=$w; cflag=2
      # Session 43 (S7b): fish reads options after the -c script too (fish -c x -C '<cmd>').
      if [ "$kind" = fish ]; then
        for ((i = i + 1; i < n; i++)); do
          case "${TA[$i]}" in -*) why="fish reads a flag after its -c script as an option"; break ;; esac
        done
      fi
      break
    fi
    [ "$cflag" -eq 2 ] && break
    # Session 43 (A1, deliberate): source "$HOME/.cargo/env" is read as source ~/.cargo/env, which
    # the guard already reads, unless the line sets HOME. Other variables stay refused.
    if [ "$kind" = source ]; then
      case "$w" in '$HOME/'*|'${HOME}/'*) home_set || w="~/${w#*/}" ;; esac
    fi
    shell_path_word "$w" "$kind" || why=$SH_WHY
    [ -z "$why" ] && [ "$W_GCUT" -eq 1 ] && [ "$sw" -eq "$last" ] && why="the script word is cut at a ( ) glob group the shell matches later"
    break
  done
  # Session 43 (from #121's review, the fail-closed backstop): the words after a script file reach
  # it as $1, $2..., and it may run them ("$@"), so each is read as the backstop reads the words
  # handed to a program it does not know (bash x.sh gh pr merge 5, source x.sh gh pr merge 5).
  if [ -z "$why" ] && [ "$cflag" -eq 0 ] && [ "$sw" -ge 0 ]; then
    local ak av alive
    for ((ak = sw - off + 1; ak < n; ak++)); do
      case "$RED_TARGETS" in *" $((off + ak)) "*) continue ;; esac
      av=${TA[$ak]}
      case "$av" in -*=*) av=${av#*=} ;; *) is_assignment "$av" && av=${av#*=} ;; esac
      alive=0; case "$W_DOLS $W_GLOBS" in *" $((off + ak)) "*) alive=1 ;; esac
      if text_runs_guarded "$av" names; then
        why="the script file is handed an argument, which names gh, git, orca, claude, pmset, wrangler, vercel or osascript, and a script may run the words it is handed"; break
      fi
      if word_unreadable "$av" "$alive"; then
        why="the script file is handed an argument, which the shell makes after the guard reads it, and a script may run the words it is handed"; break
      fi
    done
  fi
  if [ -z "$why" ]; then
    [ "$cflag" -eq 2 ] && return 0
    if [ "$cflag" -eq 0 ] && [ "$stdin" -eq 0 ] && [ "$sw" -ge 0 ]; then return 0; fi
    why="it reads its commands from standard input (a pipe into it, <<<, a heredoc, a < redirect, -s or no script word)"
  fi
  refuse "Rule: the guard reads every command a command would run (decision 36). This shell here runs commands the guard cannot show: $why. Instead: run the commands themselves, or put them in -c '...', or in a script file run by a plain path (bash path/to/script.sh)."
  return 1
}

# Look inside bash -c "..." and eval "...", so a rule cannot be dodged by wrapping the command.
# A shell that reads its script from standard input (a pipe into it, <<<, a heredoc, a < redirect,
# -s, or no script at all) runs commands the guard never reads, so it is refused (QA review 9).
# A shell given a script file by path, or -c '<script>', is allowed: the -c script is read here.
SHELL_NAMES="bash sh zsh dash ksh csh tcsh fish"
rule_nested_shell() {
  local script="" init="" sh via="" kind w k=0 sk=0 j pk="" mgr="" lw
  local -a pkc=()
  # Review 14: npx -c '<cmd>', --call '<cmd>' or --call=<cmd> (also npm exec and npm x) runs its
  # value as a shell script; pnpm exec -c and pnpm dlx -c (shell mode) run the words after them.
  # Each is read like bash -c, as a command reached through a wrapper.
  # Review 15: exec, x or dlx is found anywhere among npm's, pnpm's or yarn's leading words, past
  # their options and option values, and names are compared without regard to case. -c and the
  # others are read only before the package or command word: after it, -c is that program's own
  # (npx prettier -c . is prettier --check).
  shopt -s nocasematch
  for ((j = 0; j < ${#W[@]}; j++)); do
    w=${W[$j]}
    if [ -z "$pk" ] && [ -z "$mgr" ]; then
      case "${w##*/}" in npx|pnpx) pk=npx ;; npm) mgr=npx ;; pnpm|yarn) mgr=pnpm ;; esac
      continue
    fi
    if [ -z "$pk" ]; then   # npm, pnpm or yarn: look for exec, x or dlx before another command word
      lw=${W[$((j + 1))]-}
      plain_word "$lw" "@+:" || lw=""   # a word that is not plain is never skipped as a value (security review 15)
      case "$w" in
        exec|x|dlx) pk=$mgr ;;
        --*=*|-) ;;
        -C|--dir|--prefix|--loglevel|--workspace|-w|-F|--filter)
          case "$lw" in exec|x|dlx|"") ;; *) j=$((j + 1)) ;; esac ;;
        --*) case "$lw" in exec|x|dlx|-*|"") ;; *) j=$((j + 1)) ;; esac ;;
        -*) ;;
        *) mgr="" ;;   # another command word (run, install, test): no shell mode
      esac
      [ -n "$mgr" ] || break
      continue
    fi
    case "$pk:$w" in
      npx:-c|npx:--call) pkc+=("${W[$((j + 1))]-}"); j=$((j + 1)) ;;
      npx:--call=*) pkc+=("${w#*=}") ;;
      npx:-c?*) pkc+=("${w:2}") ;;
      npx:-p|npx:--package) j=$((j + 1)) ;;
      *:-c|*:--shell-mode) pkc+=("${W[*]:$((j + 1))}"); break ;;
      *:-*) ;;
      *) break ;;   # the package or command word: what follows is that program's own
    esac
  done
  shopt -u nocasematch
  if [ "${#pkc[@]}" -gt 0 ]; then
    VIA_WRAPPED=$((VIA_WRAPPED + 1))
    for w in "${pkc[@]}"; do [ -n "$w" ] && check_nested "$w"; done
    VIA_WRAPPED=$((VIA_WRAPPED - 1))
  fi
  # script [options] [file [command ...]] with no command starts the user's shell, which reads
  # a pipe into it (review 13). As npm run script, the word is a package script's name.
  if tool_args script; then
    case "$TA_VIA" in npm|pnpm|yarn|bun|run|run-script|x|dlx|npx|bunx|pnpx) ;; *)
      for w in "${TA[@]}"; do
        if [ "$sk" -eq 1 ]; then sk=0; continue; fi
        case "$k:$w" in 0:-[tT]) sk=1; continue ;; 0:--) k=1; continue ;; 0:-*) continue ;; esac
        k=$((k + 1))
      done
      if [ "$k" -lt 2 ]; then
        refuse "Rule: the guard reads every command a command would run (decision 36). 'script' with no command after its file starts a shell that reads its commands from standard input or the terminal, which the guard cannot show. Instead: run the commands themselves, or name the command after script's file."
        return 1
      fi ;;
    esac
  fi
  for sh in $SHELL_NAMES source .; do
    if tool_args "$sh"; then
      via=$TA_VIA; kind=$sh
      case "$sh" in source|.) kind=source ;; esac
      # tool_args compares names without regard to case, so for a file path '.' must be the word itself.
      if [ "$sh" = . ] && [ "${PROG##*/}" != . ]; then continue; fi
      shell_script "$kind" || return 1
      script=$SH_SCRIPT; init=$SH_INIT
      break
    fi
  done
  if [ -z "$script" ] && tool_args eval; then script="${TA[*]}"; via=$TA_VIA; fi
  [ -n "$script$init" ] || return 0
  if [ -n "$via" ]; then VIA_WRAPPED=$((VIA_WRAPPED + 1)); fi
  [ -n "$init" ] && check_nested "$init"
  [ -n "$script" ] && check_nested "$script"
  if [ -n "$via" ]; then VIA_WRAPPED=$((VIA_WRAPPED - 1)); fi
  return 0
}

# Review 11: a shell runs code from its environment. bash reads the file BASH_ENV names (and
# expands it, $(...) included) before its script, sh and ksh read ENV, PS4 is expanded for every
# traced line, zsh reads its start-up files from ZDOTDIR, PROMPT_COMMAND runs before each prompt,
# and SHELLOPTS or BASHOPTS can turn tracing on in every bash below. So such an assignment, in
# front of the command, through env or a wrapper, or by export, declare, typeset, local, readonly
# or setenv, is refused when its value is one the guard cannot read or a path under /dev or /proc,
# and in any case when the command starts a shell, source or '.', or names claude, gh or orca. One
# set by export or on its own (X=...; set -a) counts for every later command in the same line.
SHELL_ENV_NAMES=" BASH_ENV ENV PS4 ZDOTDIR PROMPT_COMMAND SHELLOPTS BASHOPTS "
ENV_SET=0; ENV_SOFT_SET=0
# Review 13: one of the seven anywhere in a word, with a sign that is not part of a name, or the
# word's edge, on each side: {BASH_ENV,x}, ${BASH_ENV:=...}, declare -n r=BASH_ENV.
SHELL_ENV_RE='(^|[^A-Za-z0-9_])(BASH_ENV|ENV|PS4|ZDOTDIR|PROMPT_COMMAND|SHELLOPTS|BASHOPTS)([^A-Za-z0-9_]|$)'
PLAIN_NAME_RE='^[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?$'
plain_name() { [[ $1 =~ $PLAIN_NAME_RE ]]; }
# env_name_unread, uses W: 0 when this command sets, or may set, a variable whose name the guard
# cannot read, so it may be one of the seven: {BASH,X}_ENV=, BASH_EN${X}V=, a nameref to a name
# it cannot read, ${(P)x::=...}. It reads the words in front of the program (and the program word
# when it holds an =, which brace expansion can turn into env's NAME=value), and the names after
# export, declare, typeset, local, readonly, read and printf -v, and every ${name:=...} or
# ${name=...} in the command.
ENV_UNREAD=0
env_name_unread() {
  local w name lead i nref=0 skip=0 seg g re='^([^}=:]*)(::?=|=)' opre='^[A-Za-z_][A-Za-z0-9_]*[#%/^,@][^$`{]*$'
  tool_args '//none//'
  [ "$PROG_I" -ge 0 ] || return 1
  case "$PROG" in *=*) is_assignment "$PROG" || return 0 ;; esac
  for w in "${W[@]}"; do
    case "$w" in *'${') return 0 ;; esac   # ${(P)x::=...} cut at its ( by tokenize: zsh's P flag names the variable by another
    # Each ${ in the word, nested ones too. ${kv%%=*}, ${line#*=} and ${x/a/b=c} only read kv,
    # line and x: a plain name, then # % / ^ , or @, with no $ { or backtick after it, sets nothing
    # (security review 15).
    seg=$w
    while :; do
      case "$seg" in *'${'*) seg=${seg#*'${'} ;; *) break ;; esac
      [[ $seg =~ $re ]] || continue
      g=${BASH_REMATCH[1]}
      plain_name "$g" && continue
      [[ $g =~ $opre ]] && continue
      return 0
    done
  done
  lead=${PROG##*/}
  case "$lead" in export|declare|typeset|local|readonly|read|printf|print|strftime|zstat|pcre_match) ;; *) return 1 ;; esac
  for ((i = PROG_I + 1; i < ${#W[@]}; i++)); do
    case "$RED_TARGETS" in *" $i "*) continue ;; esac   # read line <<< "$v": "$v" is the here-string, not a name (review 15)
    w=${W[$i]}
    if [ "$skip" -eq 1 ]; then skip=0; continue; fi
    case "$lead:$w" in
      # Session 43 (S8): zsh's print -v, strftime -s, zstat -A or -H and pcre_match -v or -a set
      # the variable they name, as printf -v does.
      printf:-v|print:-v|strftime:-s|zstat:-A|zstat:-H|pcre_match:-v|pcre_match:-a) skip=2; continue ;;
      printf:-v?*|print:-v?*) w=${w#-v} ;;
      printf:*|print:*|strftime:*|zstat:*|pcre_match:*) [ "$skip" -eq 2 ] || continue ;;
      read:-*[dnNptuik]) skip=1; continue ;;   # an option that takes a value, last in its cluster
      read:-*) continue ;;                      # -r, -s, -a (its array name follows and is read as a name)
      *:--) continue ;;
      *:-*n*) [ "$lead" = read ] || nref=1; continue ;;
      *:[-+]*) continue ;;
    esac
    [ "$skip" -eq 2 ] && skip=0
    name=${w%%=*}; name=${name%+}
    plain_name "$name" || return 0
    if [ "$nref" -eq 1 ] && [ "$w" != "$name" ]; then plain_name "${w#*=}" || return 0; fi
    # Review 15: declare -n r with no target takes it from the first plain r=..., which the guard
    # does not read as a name, so the target is one it cannot read.
    if [ "$nref" -eq 1 ] && [ "$w" = "$name" ]; then case "$lead" in declare|typeset|local) return 0 ;; esac; fi
    [ "$lead" = printf ] && break
  done
  return 1
}
# env_name_set_unchecked, uses W (review 15, security Blocking 3): 0 when this command sets one of
# the seven in a way whose value rule_shell_env never reads: read, printf -v, mapfile, readarray,
# getopts, a for or select loop, ${NAME:=...} or ${NAME=...}, or a nameref to one of them
# (declare -n r=BASH_ENV). Refused whatever program follows, as hash -p is: under set -a, or by a
# later export, any program that starts bash, also a script run by its path, reads it.
SEVEN_RE='^(BASH_ENV|ENV|PS4|ZDOTDIR|PROMPT_COMMAND|SHELLOPTS|BASHOPTS)(\[[^]]*\])?$'
env_name_set_unchecked() {
  local w i j lead skip=0 nref=0 nonopt=0 re='\$\{(BASH_ENV|ENV|PS4|ZDOTDIR|PROMPT_COMMAND|SHELLOPTS|BASHOPTS)(::?=|=)'
  # Round 6: ${ENV:=dev} and ${PS4:=+} with a literal value are set the guard reads (soft_set_word).
  for w in "${W[@]}"; do [[ $w =~ $re ]] && ! soft_setter_word "$w" && return 0; done
  tool_args '//none//'
  [ "$PROG_I" -ge 0 ] || return 1
  lead=${PROG##*/}
  # Round 6: for ENV in dev staging, with literal words, sets ENV or PS4 to a value the guard reads.
  if [ "$lead" = for ]; then
    w=${W[$((PROG_I + 1))]-}
    case "$w" in ENV|PS4) ;; *) [[ $w =~ $SEVEN_RE ]] && return 0; return 1 ;; esac
    [ "${W[$((PROG_I + 2))]-}" = in ] || return 0
    for ((j = PROG_I + 3; j < ${#W[@]}; j++)); do soft_value "${W[$j]}" || return 0; done
    return 1
  fi
  case "$lead" in read|printf|print|strftime|zstat|pcre_match|vared|mapfile|readarray|getopts|for|select|declare|typeset|local) ;; *) return 1 ;; esac
  for ((i = PROG_I + 1; i < ${#W[@]}; i++)); do
    case "$RED_TARGETS" in *" $i "*) continue ;; esac
    w=${W[$i]}
    if [ "$skip" -eq 1 ]; then skip=0; continue; fi
    case "$lead:$w" in
      printf:-v|print:-v|strftime:-s|zstat:-A|zstat:-H|pcre_match:-v|pcre_match:-a) skip=2; continue ;;   # session 43 (S8)
      printf:-v?*|print:-v?*) w=${w#-v} ;;
      printf:*|print:*|strftime:*|zstat:*|pcre_match:*) [ "$skip" -eq 2 ] || continue ;;
      vared:-*) continue ;;
      read:-*[dnNptuik]|mapfile:-*[dnOsuCc]|readarray:-*[dnOsuCc]) skip=1; continue ;;
      declare:-*n*|typeset:-*n*|local:-*n*) nref=1; continue ;;
      for:*|select:*) [[ $w =~ $SEVEN_RE ]] && return 0; return 1 ;;   # for NAME in ...
      *:[-+]*) continue ;;
    esac
    [ "$skip" -eq 2 ] && skip=0
    case "$lead" in
      declare|typeset|local)
        [ "$nref" -eq 1 ] && [ "$w" != "${w#*=}" ] && [[ ${w#*=} =~ $SEVEN_RE ]] && return 0
        continue ;;
      getopts) nonopt=$((nonopt + 1)); [ "$nonopt" -eq 2 ] || continue ;;   # getopts optstring NAME
      read) case "$w" in ENV|ENV\[*\]) continue ;; esac ;;   # round 6: only an interactive shell reads ENV
    esac
    [[ $w =~ $SEVEN_RE ]] && return 0
    case "$lead" in printf|print|strftime|zstat|pcre_match|vared|getopts) return 1 ;; esac
  done
  return 1
}
# scan_env_names: env_name_unread on every command of the whole line, once, before any rule, so
# order does not matter (a function or a loop can run a later export first). Sets ENV_UNREAD.
scan_env_names() {
  local t target=0
  local -a toks
  toks=("${TOKENS[@]}" "$SEP")
  W=()
  for t in "${toks[@]}"; do
    if [ "$t" != "$SEP" ]; then
      case "$t" in
        [0-9]*[\<\>]*|[\<\>]*) [[ $t =~ ^[0-9]*(\<|\>|\>\>|\<\<\<|\<\>|\>\|)$ ]] && target=1 ;;
        *) [ "$target" -eq 1 ] || W+=("$t"); target=0 ;;
      esac
      continue
    fi
    target=0
    if [ "${#W[@]}" -gt 0 ] && env_name_unread; then ENV_UNREAD=1; fi
    if [ "${#W[@]}" -gt 0 ] && git_config_env_set; then GITCFG_SET=1; fi   # KIT-301
    W=()
  done
}
starts_shell_or_tool() {   # uses W. 0 when the command runs a shell, source, '.', claude, gh or orca.
  local t
  for t in $SHELL_NAMES source claude gh orca; do tool_args "$t" && return 0; done
  tool_args . && [ "${PROG##*/}" = . ] && return 0
  # $1 = path: a program named by a path (./x.sh, /a/b, hooks/x.sh) counts too. A script run by its
  # path starts the shell its first line names, which reads BASH_ENV (review 15).
  if [ "${1-}" = path ]; then tool_args '//none//'; case "$PROG" in */*) return 0 ;; esac; fi
  return 1
}

# Round 6 (security B1, QA B-1, B-2): ENV and PS4 are softer than the other five. sh, ksh, dash and
# zsh in sh emulation read the file ENV names only when they are interactive, and a PS4 with no $,
# backtick or backslash has nothing to expand. So a literal ENV or PS4 (soft_value) is refused only
# where an interactive shell, or one reading standard input, follows (shell_interactive), and ENV
# also before claude, gh or orca, which can start one. BASH_ENV, ZDOTDIR, PROMPT_COMMAND, SHELLOPTS
# and BASHOPTS stay as fix 5 has them (zsh reads .zshenv from ZDOTDIR even when not interactive).
soft_value() {   # $1 = a value. 0 when it is a literal the guard reads and not a path under /dev or /proc.
  local v=$1
  case "${v#'~/'}" in *[!A-Za-z0-9_./:@+,%=\ -]*) return 1 ;; esac
  case "$v" in /*|'~/'*|.*) shell_path_unsafe "$v" && return 1 ;; esac
  return 0
}
# soft_setter_word, $1 = a word: 0 when every ${NAME:=...}, ${NAME=...} or ${NAME::=...} of the seven
# in it sets ENV or PS4 to a literal soft_value, so ': "${ENV:=dev}"' is read like ENV=dev.
SETTER_RE='\$\{(BASH_ENV|ENV|PS4|ZDOTDIR|PROMPT_COMMAND|SHELLOPTS|BASHOPTS)(::?=|=)([^}]*)\}'
soft_setter_word() {
  local w=$1 re='\$\{(BASH_ENV|ENV|PS4|ZDOTDIR|PROMPT_COMMAND|SHELLOPTS|BASHOPTS)(::?=|=)'
  while [[ $w =~ $SETTER_RE ]]; do
    case "${BASH_REMATCH[1]}" in ENV|PS4) ;; *) return 1 ;; esac
    case "${BASH_REMATCH[3]}" in *'$'*|*'`'*|*'{'*) return 1 ;; esac
    soft_value "${BASH_REMATCH[3]}" || return 1
    w=${w/"${BASH_REMATCH[0]}"/}
  done
  [[ $w =~ $re ]] && return 1   # a setter the guard could not cut out (no closing brace)
  return 0
}
# shell_interactive, uses W: 0 when the command starts a shell that may read ENV or expand PS4 for
# commands it reads itself: bash, sh, zsh, ksh, dash and their kin run with -i or -s, an option
# naming interactive or shinstdin, an option the guard cannot read, '-', or no script word and no
# -c (it then reads a terminal, a pipe, a here-string or a heredoc). A script by its path or -c
# '...' is not interactive: the -c body is read as its own command, at its own depth.
INTERACTIVE_SHELLS="bash sh zsh ksh dash mksh ash yash posh rbash"
shell_interactive() {
  local sh found=0 i w nm skip=0 cflag=0 off
  for sh in $INTERACTIVE_SHELLS; do tool_args "$sh" && { found=1; break; }; done
  [ "$found" -eq 1 ] || return 1
  off=$((${#W[@]} - ${#TA[@]}))
  for ((i = 0; i < ${#TA[@]}; i++)); do
    case "$RED_TARGETS" in *" $((off + i)) "*) continue ;; esac
    w=${TA[$i]}
    if [ "$skip" -eq 1 ]; then
      skip=0; nm=$(shell_opt_name "$w")
      case "$nm" in *interactive*|*stdin*) return 0 ;; esac
      plain_word "$w" || return 0
      continue
    fi
    case "$w" in
      --) [ $((i + 1)) -lt ${#TA[@]} ] && return 1; return 0 ;;   # the script word or -c body follows
      -|+) return 0 ;;
      --*)
        nm=$(shell_opt_name "${w#--}")
        case "$nm" in *interactive*|*stdin*|rcfile*|initfile*) return 0 ;; esac
        case "$w" in *[!A-Za-z0-9_=-]*) return 0 ;; esac
        case "$nm" in emulate) skip=1 ;; esac
        continue ;;
      -*|+*)
        case "$w" in *[!A-Za-z0-9_+-]*) return 0 ;; esac
        case "$w" in -*) case "${w:1}" in *[is]*) return 0 ;; esac ;; esac
        case "$sh:$w" in ksh:-*E*|mksh:-*E*) return 0 ;; esac   # session 43 (T11): ksh -E reads the file ENV names
        case "${w:1}" in *c*) cflag=1 ;; esac
        case "${w:1}" in *[oO]*) skip=1 ;; esac
        continue ;;
    esac
    return 1   # a script word, or the -c body
  done
  return 0   # no script word and no -c body: it reads standard input or the terminal
}
# words_name_tool, uses W: 0 when a word of this command, or a word inside one (a -c body), is the
# program claude, gh or orca.
words_name_tool() {
  local w p r=1
  local -a parts
  shopt -s nocasematch
  for w in "${W[@]}"; do
    # Session 43 (T1): a -c body splits commands at ; & | ( ) and line breaks too (true;gh pr list).
    p=${w//[;&|()]/ }; p=${p//$'\n'/ }
    read -r -a parts <<<"$p"
    for p in "${parts[@]}"; do case "${p##*/}" in claude|gh|orca) r=0; break 2 ;; esac; done
  done
  shopt -u nocasematch
  return "$r"
}

# Round 6 (security B2, QA B-3): where the seven names count. scan_env_mentions reads the whole line
# once, before any rule, and a name counts only where a variable is named or set: an assignment
# word (in front of the program, or as an argument: export ENV=x, make ENV=x), a bare name after
# export, declare, typeset, local, readonly, integer, float, read, for, select, print, printf,
# mapfile, readarray, getopts, vared or sysread, and ${NAME:=...}, and for the five also after unset
# (kept as fix 5 has it). A read ($ENV, ${ENV}) never counts, nor unset ENV or unset PS4. A word holding whitespace is read as a command line of its own, so a -c or eval body
# counts and free text ("Read ENV from config") does not. At the top level a bare name after a
# program the guard does not know counts too, as a set it cannot see; after a program that only
# reads text (grep ENV) it does not. It sets:
#   ENV_HARD      one of BASH_ENV, ZDOTDIR, PROMPT_COMMAND, SHELLOPTS, BASHOPTS named or set, or ENV
#                 or PS4 set to a value the guard cannot read: the line may start no shell and name
#                 no claude, gh or orca (as fix 5).
#   ENV_SOFT_ANY  ENV or PS4 set to a literal anywhere: no interactive shell anywhere in the line.
#   ENV_SOFT_TOP  ENV set, not only in front of one command, at the top level: no claude, gh or orca.
ENV_HARD=0; ENV_SOFT_ANY=0; ENV_SOFT_TOP=0
TEXT_PROGS=" grep egrep fgrep rg ag ack sed awk cat echo head tail sort uniq wc cut tr less more git gh orca claude jq yq diff ls find test [ [[ true : "
SET_PROGS=" export declare typeset local readonly integer float read for select print printf mapfile readarray getopts vared sysread "
scan_env_mentions() {
  local -a st=("${TOKENS[@]}") ss=("${TOK_SUBS[@]}") sa=("${TOK_SUBAT[@]}")
  local sg=$TOK_GSEP sc=$TOK_GCUT stt=$TOK_TSEP sgr=$TOK_GROUP
  env_scan_text "" 0
  TOKENS=("${st[@]}"); TOK_SUBS=("${ss[@]}"); TOK_SUBAT=("${sa[@]}")
  TOK_GSEP=$sg; TOK_GCUT=$sc; TOK_TSEP=$stt; TOK_GROUP=$sgr
  W=()
}
env_scan_text() {   # $1 = text (depth 0: the TOKENS already read), $2 = depth
  local t target=0
  local -a toks
  [ "$2" -gt 0 ] && tokenize_all "$1"
  toks=("${TOKENS[@]}" "$SEP")
  W=()
  for t in "${toks[@]}"; do
    if [ "$t" != "$SEP" ]; then
      case "$t" in
        [0-9]*[\<\>]*|[\<\>]*) [[ $t =~ ^[0-9]*(\<|\>|\>\>|\<\<\<|\<\>|\>\|)$ ]] && target=1 ;;
        *) [ "$target" -eq 1 ] || W+=("$t"); target=0 ;;
      esac
      continue
    fi
    target=0
    [ "${#W[@]}" -gt 0 ] && env_scan_cmd "$2"
    W=()
  done
}
# env_soft: one place where a name of the seven is set. $1 = the name; $2 = its value: 1 a literal
# soft_value, 0 one holding an expansion or a /dev or /proc path, 2 one the guard cannot see (read
# ENV, a bare name after a program it does not know); $3 = 1 when it may outlive one command
# (export, for, read, on its own), 0 in front of one command; $4 = depth.
env_soft() {
  case "$1:$2" in
    ENV:1|ENV:2|PS4:1)
      ENV_SOFT_ANY=1
      [ "$1" = ENV ] && [ "$3" -eq 1 ] && [ "$4" -eq 0 ] && ENV_SOFT_TOP=1 ;;
    *) ENV_HARD=1 ;;
  esac
  return 0
}
# Session 43: bash's builtins (compgen -b) and zsh's (${(k)builtins}, its reserved words, and the
# builtins of the modules it ships, such as zsh/datetime and zsh/stat), read on these Macs on
# 12 Dec 2026. Only one of them can set a variable in the shell that runs it.
SHELL_BUILTINS=" . : [ [[ - alias autoload bg bind bindkey break builtin bye caller cap cd chdir clone command compadd comparguments compcall compctl compdescribe compfiles compgen complete compgroups compquote compset comptags comptry compvalues continue coproc declare dirs disable disown echo echotc echoti emulate enable eval exec exit export false fc fg float foreach function functions getcap getln getopts hash help history integer jobs kill let limit local log logout noglob nocorrect pcre_compile pcre_match pcre_study popd print printf private pushd pushln pwd r read readonly rehash repeat return sched select set setcap setopt shift shopt source stat strftime suspend sysopen sysread sysseek syswrite test time times trap true ttyctl type typeset ulimit umask unalias unfunction unhash unlimit unset unsetopt vared wait whence where which zcompile zformat zftp zle zmodload zparseopts zprof zpty zregexparse zselect zsocket zstat zstyle zsystem ztcp "
is_shell_builtin() { case "$SHELL_BUILTINS" in *" $1 "*) return 0 ;; esac; return 1; }
env_scan_cmd() {   # uses W, $1 = depth
  local d=$1 i j w v pi lead name ok glob m
  local -a cw=("${W[@]}")
  local read_re='^(.*)\$(BASH_ENV|ENV|PS4|ZDOTDIR|PROMPT_COMMAND|SHELLOPTS|BASHOPTS)([^A-Za-z0-9_].*)?$'
  local asg_re='^(BASH_ENV|ENV|PS4|ZDOTDIR|PROMPT_COMMAND|SHELLOPTS|BASHOPTS)(\[[^]]*\])?(\+?=)(.*)$'
  tool_args '//none//'
  pi=$PROG_I; lead=""
  if [ "$pi" -ge 0 ]; then lead=${PROG##*/}; else pi=${#cw[@]}; fi
  # Session 43 (A8b, deliberate): the title and body of gh pr or issue create, edit or comment are
  # text gh sends, never runs, so the seven named there set nothing.
  local skipi=" " gw=""
  if [ "$(lower "$lead")" = gh ]; then
    for ((j = PROG_I + 1; j < ${#cw[@]}; j++)); do
      case "${cw[$j]}" in
        -t|-b|--title|--body) skipi+="$((j + 1)) "; j=$((j + 1)) ;;
        --title=*|--body=*) skipi+="$j " ;;
        -R|--repo|-B|--base|-H|--head|-a|--assignee|-l|--label|-m|--milestone|-p|--project|-r|--reviewer|-F|--body-file|-T|--template) j=$((j + 1)) ;;
        -*) ;;
        *) gw+="${cw[$j]} " ;;
      esac
    done
    case "$gw" in "pr create "*|"pr edit "*|"pr comment "*|"issue create "*|"issue edit "*|"issue comment "*) ;; *) skipi=" " ;; esac
  fi
  for ((i = 0; i < ${#cw[@]}; i++)); do
    w=${cw[$i]}
    case "$skipi" in *" $i "*) continue ;; esac
    [[ $w =~ $SHELL_ENV_RE ]] || continue
    if [[ $w == *[[:space:]]* ]]; then
      if [ "$d" -ge 3 ]; then ENV_HARD=1; else env_scan_text "$w" $((d + 1)); fi
      continue
    fi
    # Reads: $NAME and ${NAME}.
    v=$w
    for name in BASH_ENV ENV PS4 ZDOTDIR PROMPT_COMMAND SHELLOPTS BASHOPTS; do v=${v//"\${$name}"/}; done
    while [[ $v =~ $read_re ]]; do v="${BASH_REMATCH[1]}${BASH_REMATCH[3]}"; done
    # ${NAME:=value} and its kin.
    while [[ $v =~ $SETTER_RE ]]; do
      m=${BASH_REMATCH[0]}; name=${BASH_REMATCH[1]}   # soft_setter_word runs its own match
      ok=0; soft_setter_word "$m" && ok=1
      env_soft "$name" "$ok" 1 "$d"
      v=${v/"$m"/}
    done
    [[ $v =~ $SHELL_ENV_RE ]] || continue
    glob=1; [ "$i" -lt "$pi" ] && [ "$PROG_I" -ge 0 ] && glob=0
    if [[ $v =~ $asg_re ]]; then   # NAME=value, NAME+=value or NAME[i]=value
      name=${BASH_REMATCH[1]}; ok=0
      # Session 43 (A8a, deliberate): ENV=x as an argument of a program that is not a shell
      # builtin (make ENV=test, docker run -e ENV=prod) sets nothing in this shell; only a builtin
      # can. The other six names keep their reading (decision 98 names ENV only).
      case "$name" in ENV)
        if [ "$PROG_I" -ge 0 ] && [ "$i" -gt "$PROG_I" ] && ! is_shell_builtin "$lead"; then continue; fi ;;
      esac
      if [ -z "${BASH_REMATCH[2]}" ] && [ "${BASH_REMATCH[3]}" = "=" ] && soft_value "${BASH_REMATCH[4]}" && ! [[ ${BASH_REMATCH[4]} =~ $SHELL_ENV_RE ]]; then ok=1; fi
      env_soft "$name" "$ok" "$glob" "$d"
      continue
    fi
    if [[ $v =~ $SEVEN_RE ]]; then   # a bare name
      name=${v%%\[*}
      [ "$i" -eq "$PROG_I" ] && continue   # the program word: a program named ENV
      case "$lead:$name" in unset:ENV|unset:PS4|unsetenv:ENV|unsetenv:PS4) continue ;; esac
      # Session 43 (A4, deliberate): a plain unset of the other five removes a value and sets none.
      # An option other than -v (unset -f, -n: a function or a nameref's target) stays refused.
      if [ "$lead" = unset ] || [ "$lead" = unsetenv ]; then
        ok=1
        for ((j = PROG_I + 1; j < i; j++)); do case "${cw[$j]}" in -v|--) ;; -*|+*) ok=0 ;; esac; done
        [ "$ok" -eq 1 ] || ENV_HARD=1
        continue
      fi
      if [ "$lead" = for ] && [ "$i" -eq $((PROG_I + 1)) ]; then
        ok=1; [ "${cw[$((i + 1))]-}" = in ] || ok=0
        for ((j = i + 2; j < ${#cw[@]}; j++)); do soft_value "${cw[$j]}" || ok=0; done
        env_soft "$name" "$ok" 1 "$d"; continue
      fi
      case "$SET_PROGS" in
        *" $lead "*)
          case "$lead" in export|declare|typeset|local|readonly|integer|float) ok=1 ;; *) ok=2 ;; esac
          env_soft "$name" "$ok" 1 "$d"; continue ;;
      esac
      case "$TEXT_PROGS" in *" $lead "*) continue ;; esac
      [ "$d" -eq 0 ] && env_soft "$name" 2 1 "$d"   # a set the guard cannot see; free text below the top
      continue
    fi
    # The name inside a larger word: --flag=ENV, X=BASH_ENV, {BASH_ENV,x}, ${#ENV}, ${ENV:-x}.
    case "$v" in *'${'*) continue ;; esac   # a read with an operator; its setters are cut out above
    [ "$d" -eq 0 ] || continue
    case "$TEXT_PROGS" in *" $lead "*) [ "$i" -gt "$PROG_I" ] && continue ;; esac
    [[ $v =~ (^|[^A-Za-z0-9_])(BASH_ENV|ZDOTDIR|PROMPT_COMMAND|SHELLOPTS|BASHOPTS)([^A-Za-z0-9_]|$) ]] && ENV_HARD=1
  done
  W=("${cw[@]}")
}

rule_shell_env() {
  local i n=${#W[@]} w name v found=0 exported=0 upto lead soft=0
  local msg="Rule: the guard reads every command a command would run (decision 36). BASH_ENV, ENV, PS4, ZDOTDIR, PROMPT_COMMAND, SHELLOPTS and BASHOPTS make a shell run code from its environment, which the guard never reads."
  tool_args '//none//'; upto=$PROG_I; [ "$upto" -ge 0 ] || upto=$n
  lead=${PROG##*/}   # after builtin, command and other wrappers (review 12)
  # Review 15: one of the seven set by read, printf -v, ${NAME:=...}, a for loop or a nameref, or a
  # variable whose name the guard cannot read (ENV_UNREAD, from scan_env_names; this command too,
  # for a nested one), is refused whatever program follows, as hash -p is.
  if env_name_set_unchecked; then
    refuse "$msg This command sets one by read, printf -v, \${NAME:=...}, mapfile, getopts, a for loop or a nameref, whose value the guard never reads. Instead: leave them alone."
    return 1
  fi
  env_name_unread && ENV_UNREAD=1
  if [ "$ENV_UNREAD" -eq 1 ]; then
    refuse "$msg This command sets a variable whose name the guard cannot read ({A,B}_ENV, A\${X}B, a nameref with no target), so it may be one of them. Instead: spell every variable name out."
    return 1
  fi
  # A command that starts a shell or names claude, gh or orca may not appear in a line that names
  # one of the five, or sets ENV or PS4 to a value the guard cannot read, where a variable is named
  # or set (ENV_HARD, from scan_env_mentions; review 12, 13, round 6).
  if [ "$ENV_HARD" -eq 1 ]; then
    if starts_shell_or_tool || [ "$RUNS_TOOLS" -eq 1 ]; then
      refuse "$msg This command names one and starts a shell, or names claude, gh or orca. Instead: leave them alone, and run the shell or the command without them."
      return 1
    fi
  fi
  # Round 6: a literal ENV or PS4 set anywhere in the line, and an interactive shell anywhere in it,
  # in any order; ENV set at the top level, not only in front of one command, and claude, gh or orca
  # anywhere in the line (they can start an interactive shell).
  if [ "$ENV_SOFT_ANY" -eq 1 ] && shell_interactive; then
    refuse "$msg This line sets ENV or PS4 and starts an interactive shell, or one that reads its commands from standard input, which reads them. Instead: run the shell with a script path (bash ./x.sh) or -c '...', or leave ENV and PS4 alone."
    return 1
  fi
  if [ "$ENV_SOFT_TOP" -eq 1 ] && [ "$RUNS_TOOLS" -eq 1 ]; then
    refuse "$msg This line sets ENV and names claude, gh or orca, which can start an interactive shell that reads it. Instead: leave ENV alone in this command, or run claude, gh or orca in a command of its own."
    return 1
  fi
  tool_args '//none//'; upto=$PROG_I; [ "$upto" -ge 0 ] || upto=$n
  lead=${PROG##*/}
  case "$lead" in export|declare|typeset|local|readonly|setenv) upto=$n; exported=1 ;; esac
  for ((i = 0; i < upto; i++)); do
    w=${W[$i]}
    name=${w%%=*}; name=${name%+}
    [ "$lead" = setenv ] && [ "$i" -eq 1 ] && name=$w
    case "$SHELL_ENV_NAMES" in *" $name "*) ;; *) continue ;; esac
    case "$w" in *=*) v=${w#*=} ;; *) v=""; [ "$lead" = setenv ] && v=${W[$((i + 1))]-} ;; esac
    if [ -n "$v" ]; then
      case "${v#'~/'}" in *[!A-Za-z0-9_./:@+,%=\ -]*)
        refuse "$msg '$name' here holds a value the guard cannot read (a \$, a command or a glob). Instead: leave $name alone."; return 1 ;;
      esac
      case "$v" in /*|'~/'*|.*) if shell_path_unsafe "$v"; then refuse "$msg '$name' here names a path under /dev or /proc. Instead: leave $name alone."; return 1; fi ;; esac
    fi
    # Round 6: a literal ENV or PS4 (not +=) is soft: only an interactive shell reads it.
    case "$name:$w" in ENV:ENV=*|ENV:ENV|PS4:PS4=*|PS4:PS4) [ "$name" = ENV ] && soft=1; continue ;; esac
    found=1
  done
  [ "$PROG_I" -lt 0 ] && exported=1   # X=...; on its own: set -a or a later export may pass it on
  [ "$soft" -eq 1 ] && [ "$exported" -eq 1 ] && ENV_SOFT_SET=1
  # ENV in front of this command, or set by an earlier one in a nested body, and claude, gh or orca
  # in this command, also inside a -c body.
  if { [ "$soft" -eq 1 ] || [ "$ENV_SOFT_SET" -eq 1 ]; } && words_name_tool; then
    refuse "$msg This command sets ENV and names claude, gh or orca, which can start an interactive shell that reads it. Instead: leave ENV alone in this command, or run claude, gh or orca in a command of its own."
    return 1
  fi
  if [ "$found" -eq 1 ] && [ "$exported" -eq 1 ]; then ENV_SET=1; fi
  if [ "$found" -eq 1 ] || [ "$ENV_SET" -eq 1 ]; then
    if starts_shell_or_tool path || { [ "$ENV_SET" -eq 1 ] && [ "$RUNS_TOOLS" -eq 1 ]; }; then
      refuse "$msg This command sets one and starts a shell (also a script run by its path), or names claude, gh or orca. Instead: leave them alone, and run the shell or the command without them."
      return 1
    fi
  fi
  return 0
}

# Review 11: hash -p <path> <name> (bash) and hash <name>=<path> (zsh) give a program another name,
# so a later word the guard reads as 'o' runs gh or orca. Agents never need it, so it is refused
# in every command, not only one that names a tool: hash -p /opt/homebrew/bin/orc? o names none
# (review 13). G62's rule runs first and keeps its own reason for git.
rule_hash_names() {
  local w
  tool_args hash || return 0
  for w in "${TA[@]}"; do
    case "$w" in
      -*p*|*=*)
        refuse "Rule: the guard must know which program a command runs (decision 36). This 'hash' option gives a program another name, which the guard does not follow. Instead: call the program by its own name or path."
        return 1 ;;
    esac
  done
  return 0
}

# Session 43 (KIT-134): shell builtins that take code, or a name for a program, as an argument.
# trap's body, emulate's -c and mapfile's -C callback run later as commands, so they are read as
# commands. A name the shell keeps programs, aliases or functions under (zsh's commands, aliases,
# functions; bash's BASH_CMDS, BASH_ALIASES) gives a program another name, as hash -p does. An
# alias used later in the line, or naming gh, claude or orca, runs a command the guard cannot
# follow. An array subscript holding $( ) or a backtick in a quoted word is run when a builtin
# (printf -v, read, declare, unset, let) reads it as a name. zsh reads repeat's count as arithmetic.
CODE_NAMES_RE='^(commands|aliases|galiases|saliases|functions|dis_functions|BASH_CMDS|BASH_ALIASES)\['
SUBSCRIPT_CODE_RE='[A-Za-z_][A-Za-z0-9_]*\[[^]]*(\$\(|`)'
rule_code_builtins() {
  local w j lead name v
  local -a body=()
  for w in "${W[@]}"; do
    name=${w%%=*}
    if [[ $w == *=* && $name =~ $CODE_NAMES_RE ]]; then
      refuse "Rule: the guard must know which program a command runs (decision 36). This shell assignment gives a program, an alias or a function another name, which the guard does not follow. Instead: call the program by its own name or path."
      return 1
    fi
    if [[ $w =~ $SUBSCRIPT_CODE_RE ]]; then
      refuse "Rule: the guard reads every command a command would run (decision 36). An argument is an array name whose subscript holds a command, which the shell runs when a builtin reads the name. Instead: compute the subscript first, in its own command."
      return 1
    fi
  done
  for ((j = 0; j < ${#W[@]}; j++)); do   # repeat <count> in front of the command
    w=${W[$j]}
    case "$w" in
      repeat)
        case "${W[$((j + 1))]-}" in *['$`[(']*)
          refuse "Rule: the guard reads every command a command would run (decision 36). zsh reads repeat's count as arithmetic, which can run a command. Instead: write the count as a number."
          return 1 ;;
        esac
        j=$((j + 1)) ;;
      if|then|else|elif|do|while|until|'!'|'{'|sudo|doas|env|command|builtin|exec|time|nohup|nice|noglob|nocorrect) ;;
      *=*) is_assignment "$w" || break ;;
      *) break ;;
    esac
  done
  tool_args '//none//'
  [ "$PROG_I" -ge 0 ] || return 0
  lead=${PROG##*/}
  case "$lead" in
    trap)
      for ((j = PROG_I + 1; j < ${#W[@]}; j++)); do
        w=${W[$j]}
        case "$w" in --) continue ;; -[lp]*) return 0 ;; -) return 0 ;; esac
        body+=("$w"); break
      done ;;
    emulate)
      for ((j = PROG_I + 1; j < ${#W[@]}; j++)); do
        [ "${W[$j]}" = -c ] && { body+=("${W[$((j + 1))]-}"); j=$((j + 1)); }
      done ;;
    mapfile|readarray)
      for ((j = PROG_I + 1; j < ${#W[@]}; j++)); do
        w=${W[$j]}
        case "$w" in
          -*C) body+=("${W[$((j + 1))]-}"); j=$((j + 1)) ;;
          -*C?*) body+=("${w#*C}") ;;
          -*[dnOsuc]) j=$((j + 1)) ;;
        esac
      done ;;
    alias)
      for ((j = PROG_I + 1; j < ${#W[@]}; j++)); do
        w=${W[$j]}
        case "$w" in -*) continue ;; *=*) ;; *) continue ;; esac
        name=${w%%=*}; v=${w#*=}
        if case " $CMD_WORDS " in *" $name "*) true ;; *) false ;; esac; then
          refuse "Rule: the guard must know which program a command runs (decision 36). This line defines an alias and uses it, so the guard cannot tell what it runs. Instead: call the program by its own name."
          return 1
        fi
        body+=("$v")
      done ;;
    *) return 0 ;;
  esac
  for v in "${body[@]}"; do [ -n "$v" ] && check_nested "$v"; done
  return 0
}

# ---------------------------------------------------------------- session 43: the backstop

# Session 43 (KIT-134, decision 98): a program the guard does not know may not be handed gh, git,
# orca, claude, pmset, wrangler, vercel or osascript, or a program word the guard cannot read, in
# its arguments, its NAME=value words, or literal text fed to its standard input (an echo or printf
# piped into it, a here-string, a heredoc). It fails closed for every launcher, known or not
# (tmux, screen, expect, ssh, at, make --eval, sed's e command...). Known programs: those that never
# run what they are given, and those other rules read.
GUARDED_NAMES=" gh git orca claude codex sudo doas pmset wrangler vercel netlify fly flyctl osascript "
GUARDED_RE='(^|[^A-Za-z0-9_.-])(gh|git|orca|claude|codex|sudo|doas|pmset|wrangler|vercel|netlify|fly|flyctl|osascript)$'
KNOWN_PROGS=" function for select case in esac done fi then else elif do while until echo printf print cat head tail grep egrep fgrep rg ag ack sort uniq wc cut tr diff cmp comm paste column nl fold base64 shasum md5 ls stat file du df date basename dirname realpath readlink pwd mkdir touch cp mv ln rm rmdir chmod tee which type whereis whence hash sleep true false : test [ [[ jq yq cd pushd popd export declare typeset local readonly unset set shift return exit wait read let source . eval trap alias unalias emulate mapfile readarray setopt unsetopt shopt getopts printenv gh orca claude curl wget http xh pmset wrangler vercel netlify fly flyctl osascript open find bash sh zsh dash ksh csh tcsh fish mksh ash yash posh rbash "
# names_guarded, $1 = a word: 0 when it ends in one of those names, in any case (GH, Git). It
# matches without a subprocess, so a long argument stays quick to read.
names_guarded() {
  local r=1
  shopt -s nocasematch
  [[ $1 =~ $GUARDED_RE ]] && r=0
  shopt -u nocasematch
  return "$r"
}
INTERPRETERS_RE='^(python[0-9.]*|pypy[0-9.]*|node|nodejs|bun|deno|perl[0-9.]*|ruby[0-9.]*|php[0-9.]*|awk|gawk|nawk|mawk)$'
# var_tainted, $1 = a variable name: 0 when this line may set it to a value the guard cannot read.
# A name the line never sets comes from the session's environment, which no command changes. A
# name set only to plain words (x=api, for f in a b *.json) is read; any other set (read x,
# x=$(...), export x, a bare x anywhere else) taints it. Positional names ($1, $@, $*) always do.
var_tainted() {
  local name=$1 t prev="" inlist=0 v
  case "$name" in [0-9]|@|'*') return 0 ;; esac
  case "$CMD_SPACED" in *" $name "*) return 0 ;; esac
  for t in $CMD_WORDS; do
    if [ "$inlist" -eq 1 ]; then
      case "$t" in ';'|do) inlist=0 ;; in) ;; *)
        plain_or_safe_glob "$t" || return 0
        names_guarded "$t" && return 0 ;;
      esac
      prev=$t; continue
    fi
    case "$t" in
      "$name"=*|"$name"+=*|"$name"\[*)
        v=${t#*=}
        plain_word "$v" "@+:" || return 0
        names_guarded "$v" && return 0 ;;
      "$name")
        case "$prev" in for|select) inlist=1 ;; *) return 0 ;; esac ;;
    esac
    prev=$t
  done
  return 1
}
plain_or_safe_glob() {   # $1 = a word: plain, or a glob that cannot name a guarded program
  plain_word "$1" "@+:" && return 0
  case "$1" in *['$`{']*) return 1 ;; esac
  glob_may_name "$1" && return 1
  return 0
}
# glob_may_name, $1 = a word with a glob: 0 when the shell could make it a guarded program. A bare
# pattern (g?) matches a file in the folder, and its name is then looked up on PATH; a pattern in an
# absolute folder (/opt/homebrew/bin/g?) can match the program itself. A pattern in a folder of the
# project (src/*) can only name a file there, which the guard treats as any script.
glob_may_name() {
  local w=$1 d=${1%/*} b=${1##*/} n r=1
  if [ "$w" != "$b" ]; then
    case "$d" in /*|'~'*|*..*) ;; *) return 1 ;; esac   # src/*/x.ts names only files of the project
    case "$d" in *['*?[']*) return 0 ;; esac
  fi
  shopt -s nocasematch
  for n in $GUARDED_NAMES; do [[ $n == $b ]] && { r=0; break; }; done
  shopt -u nocasematch
  return "$r"
}
# word_unreadable, $1 = a word in a program's place, $2 = 1 when the shell expands it there
# (unquoted, or text another shell will run). 0 when the shell may make it a program the guard
# cannot name: an expansion whose value the line may choose, a glob or brace list, zsh's =name or
# ~name. A quoted word with a literal start that is not a folder ("app:$(git rev-parse HEAD)")
# cannot be a program name.
word_unreadable() {
  local w=$1 live=$2 pre rest re='\$([A-Za-z_][A-Za-z0-9_]*|[0-9@*#?$!-])'
  case "$w" in -*|"") return 1 ;; esac
  case "$w" in =[A-Za-z]*|'~'[A-Za-z]*) return 0 ;; esac
  if [ "$live" -eq 1 ]; then
    # Braces in a path inside the project ("src/**/*.{ts,tsx}") make only paths there.
    case "$w" in *'{'*,*'}'*|*'{'*..*'}'*)
      pre=${w%%'{'*}
      case "$pre" in /*|'~'*|*..*) return 0 ;; */*) ;; *) return 0 ;; esac
      case "$w" in *..*/*|*/..*) return 0 ;; esac ;;
    esac
    case "$w" in *['*?[']*) glob_may_name "$w" && return 0 ;; esac
  fi
  case "$w" in *'$'*|*'`'*) ;; *) return 1 ;; esac
  pre=${w%%[\$\`]*}
  if [ "$live" -eq 0 ] && [ -n "$pre" ] && [[ $pre != */ ]]; then return 1; fi
  case "$w" in *'`'*|*'$('*|*'$') return 0 ;; esac
  rest=$w
  # Save each match before var_tainted runs: its own =~ tests overwrite BASH_REMATCH, and the
  # loop would then never shorten rest.
  local m n
  while [[ $rest =~ \$\{([A-Za-z_][A-Za-z0-9_]*)\} ]]; do   # ${name}
    m=${BASH_REMATCH[0]}; n=${BASH_REMATCH[1]}
    var_tainted "$n" && return 0
    rest=${rest/"$m"/}
  done
  while [[ $rest =~ $re ]]; do
    m=${BASH_REMATCH[0]}; n=${BASH_REMATCH[1]}
    var_tainted "$n" && return 0
    rest=${rest/"$m"/}
  done
  case "$rest" in *'$'*) return 0 ;; esac   # ${x:-gh}, $=x, $~x and other forms
  return 1
}
# text_runs_guarded, $1 = text another program may run as commands. 0 when one of its commands has
# a guarded program, or a program word the guard cannot read, as its program; or, with $2 = names,
# when any word in it names a guarded program (sed's 1e gh ..., make's x: ; gh ...).
# Settings git, gh or ssh run as a command, read wherever the line sets them.
CMD_SETTING_RE='^(GIT_|GH_|SSH_|LESS|EDITOR$|VISUAL$|PAGER$|BROWSER$|MANPAGER$)'
# code_path_fed, $1 = a code file an interpreter is given: 0 when it is standard input or another
# open file (-, /dev/stdin, /dev/fd/0, a number), so the code is the text fed to the command.
code_path_fed() {
  local r=1
  shopt -s nocasematch
  case "/$1" in /-|*/stdin|*/tty*|*/pty*|*/console|*/fd/*|*/fd) r=0 ;; esac
  case "${1##*/}" in ""|*[!0-9]*) ;; *) r=0 ;; esac
  shopt -u nocasematch
  return "$r"
}
# Text that may set a variable the guard cannot follow: an assignment, or a builtin that sets one
# (read, for, set in expect or Tcl, eval, source).
TEXT_SETS_RE='(^|[[:space:];&|(])([A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?=|(read|for|select|getopts|mapfile|readarray|printf|declare|typeset|local|export|set|let|eval|source|\.|vared|zparseopts)([[:space:]]|$))'
# A word in it that holds a space, a separator, a quote or a backslash is read again as text of its
# own, three levels deep (tmux new "sh -c 'gh ...'", eval 'g""h'); deeper text is refused.
# $3 = the depth. Words of text another program runs (text of more than one word, or text read
# again) are expanded by that program's shell, so their globs and braces are live; and where the
# text may set a variable, a word with an expansion is unreadable ('a=g b=h && $a$b ...').
text_runs_guarded() {
  local text=$1 mode=${2-} depth=${3:-0} t b r=1 inner=0 sets=0 nested_mode=names
  [ "$mode" != literal-names ] || nested_mode=literal-names
  local -a sw sta st
  # Quick answer: text with no quote, escape, expansion, glob or brace and none of the names in it
  # cannot spell one of them, so it is not split into words (a long plain argument stays fast).
  case "$text" in *[\$\`\\\'\"*?[{}~=\(\)\<\>!#^]*) ;; *)
    shopt -s nocasematch
    case "$text" in *gh*|*git*|*orca*|*claude*|*codex*|*sudo*|*doas*|*pmset*|*wrangler*|*vercel*|*netlify*|*fly*|*osascript*) ;; *) r=0 ;; esac
    shopt -u nocasematch
    [ "$r" -eq 0 ] && return 1 ;;
  esac
  if [ "$depth" -gt 0 ] || [[ $text == *[[:space:]\;\&\|]* ]]; then
    inner=1
    [[ $text =~ $TEXT_SETS_RE ]] && sets=1
  fi
  sw=("${W[@]}"); sta=("${TA[@]}")
  local sprog=$PROG spi=$PROG_I svia=$TA_VIA
  # Security review 4, N2 (QA N-c): HD_BAD and NUMGLOB are kept for the line itself. A heredoc in
  # this text that the guard cannot read makes the text one that may run anything (fail closed).
  local shd=$HD_BAD sng=$NUMGLOB
  HD_BAD=0
  tokenize_all "$text"
  if [ "$HD_BAD" -eq 1 ]; then HD_BAD=$shd; NUMGLOB=$sng; W=("${sw[@]}"); TA=("${sta[@]}"); PROG=$sprog; PROG_I=$spi; TA_VIA=$svia; return 0; fi
  HD_BAD=$shd; NUMGLOB=$sng
  st=("${TOKENS[@]}" "$SEP")
  W=()
  for t in "${st[@]}"; do
    if [ "$t" != "$SEP" ]; then
      W+=("$t")
      if [ "$mode" = names ] || [ "$mode" = literal-names ]; then
        names_guarded "$t" && { r=0; break; }
        if [ "$mode" = names ] && [ "$inner" -eq 1 ]; then
          case "$t" in *[\$\`]*) [ "$sets" -eq 1 ] && { r=0; break; } ;; esac
          case "$t" in *[\$\`*?[{]*) word_unreadable "$t" 1 && { r=0; break; } ;; esac
        fi
      fi
      if [[ $t == *[[:space:]\;\&\|\'\"\\]* ]]; then
        if [ "$depth" -ge 3 ]; then
          [ "$mode" = literal-names ] && continue
          r=0; break
        fi
        text_runs_guarded "$t" "$nested_mode" $((depth + 1)) && { r=0; break; }
      fi
      continue
    fi
    if [ "${#W[@]}" -gt 0 ]; then
      tool_args '//none//'
      if [ "$PROG_I" -ge 0 ]; then
        b=${PROG##*/}; b=${b%%@*}
        names_guarded "$b" && { r=0; break; }
        [ "$mode" != literal-names ] || { W=(); continue; }
        # zsh's extended glob signs (gi#t, ^x) can spell a name too. A one-word value
        # (PATH=/x:$PATH) is read by word_unreadable alone.
        if [ "$inner" -eq 1 ]; then
          [ "$sets" -eq 1 ] && case "$PROG" in *'$'*|*'`'*) r=0; break ;; esac
          case "${PROG:1}" in *'#'*|*'^'*) r=0; break ;; esac
        fi
        word_unreadable "$PROG" 1 && { r=0; break; }
      fi
    fi
    W=()
  done
  W=("${sw[@]}"); TA=("${sta[@]}"); PROG=$sprog; PROG_I=$spi; TA_VIA=$svia
  return "$r"
}
# The literal text fed to this command's standard input: a here-string's word (W_HSTR), the
# heredocs of the line (STDIN_TEXT), and the words of an echo, printf or print piped into it.
W_HSTR=""; W_PIPED=0; W_HEREDOC=0; W_PROCSUB=0; LAST_TEXT=""
stdin_text_runs() {
  local t=$W_HSTR
  [ "$W_HEREDOC" -eq 1 ] && t+=$'\n'$STDIN_TEXT
  [ "$W_PIPED" -eq 1 ] && t+=$'\n'$LAST_TEXT
  [ -n "${t//[[:space:]]/}" ] || return 1
  text_runs_guarded "$t"
}
UNKNOWN_MSG="Rule: the guard reads every command a command would run (decision 36, decision 98)."
UNKNOWN_FIX="Instead: run protected operations as separate commands with their names and options written out."

# A fixed print-only sed program can read through patterns and file names. Options for in-place
# editing or additional scripts, and scripts that can execute or write, go to the normal checks.
sed_print_only() {
  local program=$1 word
  shift
  local address='([0-9]+|\$|/([^/\\]|\\.)*/)' program_re
  program_re="^($address(,$address)?)?p$"
  [[ $program =~ $program_re ]] || return 1
  for word in "$@"; do
    case "$word" in --) return 0 ;; -?*|'$'*|'`'*|\{*|\**|\?*|\[*) return 1 ;; esac
  done
  return 0
}
# The argument places of git that git runs as commands, and git's message and pattern values.
git_arg_check() {
  local i n=${#TA[@]} w v sub="" runs=0 skip=0 key
  for ((i = 0; i < n; i++)); do
    w=${TA[$i]}
    if [ "$skip" -eq 1 ]; then skip=0; continue; fi
    v=""; runs=0
    if [ -z "$sub" ]; then
      case "$w" in
        -c|--config-env) v=${TA[$((i + 1))]-}; skip=1; runs=1 ;;
        --config-env=*) v=${w#*=}; runs=1 ;;
        -C|--namespace|--git-dir|--work-tree|--exec-path|--super-prefix) skip=1; continue ;;
        -*) continue ;;
        *) sub=$w; continue ;;
      esac
    else
      case "$sub:$w" in
        rebase:-x|rebase:--exec|difftool:-x|difftool:--extcmd|*:--upload-pack|*:--receive-pack|*:-u|archive:--exec|filter-branch:--*-filter|filter-branch:--*-command)
          v=${TA[$((i + 1))]-}; skip=1; runs=1 ;;
        rebase:--exec=*|difftool:--extcmd=*|*:--upload-pack=*|*:--receive-pack=*|archive:--exec=*|filter-branch:--*=*) v=${w#*=}; runs=1 ;;
        rebase:-x?*) v=${w#-x}; runs=1 ;;
        *:-m|*:--message|*:-F|*:--file|*:--grep|*:-S|*:-G|*:--format|*:--pretty|*:-e|*:--author|*:--committer|*:-t|*:--template) skip=1; continue ;;
        *:-m?*|*:--message=*|*:--grep=*|*:-S?*|*:-G?*|*:--format=*|*:--pretty=*|*:--author=*|*:--committer=*) continue ;;
        grep:*) continue ;;   # git grep: every word is a pattern or a path
        *:-*) case "$w" in *=*) v=${w#*=} ;; *) continue ;; esac ;;
        bisect:*) [ "${TA[$((i - 1))]-}" = run ] && runs=2; v=$w ;;
        submodule:*) case " ${TA[*]:0:$i} " in *" foreach "*) runs=1 ;; esac; v=$w ;;
        *) v=$w ;;
      esac
    fi
    [ -n "$v" ] || continue
    # bisect run's words and submodule foreach's body run; so does any -c value (alias.x=!...).
    if [ "$runs" -ge 1 ]; then
      key=${v%%=*}; [ "$key" != "$v" ] && [ "$runs" -eq 1 ] && case "$sub" in "") v=${v#*=} ;; esac
      if text_runs_guarded "${v#!}" names || { [ "$runs" -eq 2 ] && word_unreadable "$v" 1; }; then
        refuse "$UNKNOWN_MSG git runs a value as a command here, and it names gh, git, orca or claude, or a program the guard cannot read. $UNKNOWN_FIX"
        return 1
      fi
      continue
    fi
    # Any other word: a path (it holds a /) is never run; a word naming a guarded program is refused.
    case "$v" in !*) ;; */*) continue ;; esac
    if names_guarded "$v" || { [[ $v == *[[:space:]]* || $v == !* ]] && text_runs_guarded "${v#!}" names; }; then
      refuse "$UNKNOWN_MSG git is handed a word, which names gh, git, orca or claude; git can run its words through an alias, a hook option or a subcommand. $UNKNOWN_FIX"
      return 1
    fi
  done
  return 0
}
rule_unknown_program() {
  local i j n=${#W[@]} w v lead live via="" code=-1 script=-1 mode=literal-names
  tool_args '//none//'
  # A setting a guarded program runs as a command (GIT_PAGER, GIT_CONFIG_VALUE_0, GH_EDITOR), made
  # for later commands by an assignment-only command or by export, declare and the like.
  if [ "$PROG_I" -lt 0 ] || case "${PROG##*/}" in export|declare|typeset|local|readonly) true ;; *) false ;; esac; then
    for ((j = 0; j < n; j++)); do
      w=${W[$j]}
      is_assignment "$w" || continue
      [[ ${w%%=*} =~ $CMD_SETTING_RE ]] || continue
      v=${w#*=}
      live=0; case "$W_DOLS $W_GLOBS" in *" $j "*) live=1 ;; esac
      if text_runs_guarded "${v#!}" names || word_unreadable "$v" "$live"; then
        refuse "$UNKNOWN_MSG The environment setting is a command git or gh may run, and it names gh, git, orca, claude, pmset, wrangler, vercel or osascript, or is made after the guard reads it. $UNKNOWN_FIX"
        return 1
      fi
    done
  fi
  # Wrappers before the program (xargs adds words from standard input).
  for ((j = 0; j < n; j++)); do
    [ "$PROG_I" -ge 0 ] && [ "$j" -ge "$PROG_I" ] && break
    case "${W[$j]##*/}" in xargs) via=xargs ;; esac
  done
  # T7b: xargs -I G G ... names the program by its placeholder, which xargs fills from its input.
  if [ "$via" = xargs ] && [ "$PROG_I" -ge 0 ]; then
    for ((j = 0; j < PROG_I; j++)); do
      case "${W[$j]}" in
        -I|-J|-i|--replace) [ "${W[$((j + 1))]-}" = "$PROG" ] && { refuse "$UNKNOWN_MSG xargs names the program by its placeholder, which it fills from its input. $UNKNOWN_FIX"; return 1; } ;;
        -I?*|-J?*|-i?*|--replace=*) v=${W[$j]#-?}; v=${v#*=}; [ "$v" = "$PROG" ] && { refuse "$UNKNOWN_MSG xargs names the program by its placeholder, which it fills from its input. $UNKNOWN_FIX"; return 1; } ;;
      esac
    done
  fi
  if [ "$PROG_I" -lt 0 ] || [ "$via" = xargs ]; then
    # Only wrappers (xargs env), or xargs: the words come from standard input.
    if stdin_text_runs; then
      refuse "$UNKNOWN_MSG The text fed to this command's standard input names gh, git, orca or claude, or a program the guard cannot read, and the command may run it. $UNKNOWN_FIX"
      return 1
    fi
    [ "$PROG_I" -ge 0 ] || return 0
  fi
  lead=$(lower "${PROG##*/}")
  TA=("${W[@]:$((PROG_I + 1))}")   # tool_args fills TA only for the program it is asked for
  case "$lead:${TA[0]-}" in
    command:-v|command:-V) return 0 ;;
    sed:-n)
      [ "$W_PROCSUB" -eq 0 ] && case "$W_DOLS $W_DQDOLS $W_GLOBS" in
        *" $((PROG_I + 1)) "*|*" $((PROG_I + 2)) "*) ;;
        *) sed_print_only "${TA[1]-}" "${TA[@]:2}" && return 0 ;;
      esac ;;
    codex:app-server) codex_read_only && return 0 ;;
  esac
  # NAME=value words in front of any program: a pager, editor, ssh or config setting a program
  # runs (GIT_PAGER, GIT_CONFIG_VALUE_0='!gh ...', GH_PAGER) may not name a guarded program.
  for ((j = 0; j < PROG_I; j++)); do
    w=${W[$j]}
    is_assignment "$w" || continue
    v=${w#*=}
    # A value with a space, separator, quote or backslash is read as text (GIT_CONFIG_VALUE_0='!g""h');
    # a one-word value is checked for the names (PATH=/x:$PATH reads the old PATH).
    if case "$v" in *[[:space:]\;\&\|\'\"\\]*) text_runs_guarded "${v#!}" names ;; *) names_guarded "${v#!}" ;; esac; then
      refuse "$UNKNOWN_MSG The environment setting in front of the program names gh, git, orca, claude, pmset, wrangler, vercel or osascript, which the program may run. $UNKNOWN_FIX"
      return 1
    fi
    if [ "$lead" = git ] || ! case "$KNOWN_PROGS" in *" $lead "*) true ;; *) false ;; esac; then
      live=0; case "$W_DOLS $W_GLOBS" in *" $j "*) live=1 ;; esac
      if word_unreadable "$v" "$live"; then
        refuse "$UNKNOWN_MSG The environment setting in front of the program is made after the guard reads it (a variable this line sets, a command, a glob or braces), so it may run gh, git, orca or claude. $UNKNOWN_FIX"
        return 1
      fi
    fi
  done
  if [ "$lead" = git ]; then git_arg_check; return; fi
  case "$KNOWN_PROGS" in *" $lead "*) return 0 ;; esac
  case "$lead:$via" in
    sed:*|ssh:*|mosh:*|tmux:*|screen:*|expect:*|at:*|batch:*|make:*|gmake:*|just:*|parallel:*|entr:*|kill:*|xargs:*|*:xargs) mode=names ;;
  esac
  if stdin_text_runs; then
    refuse "$UNKNOWN_MSG This is a program the guard does not know, and the text fed to its standard input names gh, git, orca or claude, or a program the guard cannot read. $UNKNOWN_FIX"
    return 1
  fi
  for ((j = 0; j < n; j++)); do
    [ "$j" -eq "$PROG_I" ] && continue
    case "$RED_TARGETS" in *" $j "*) continue ;; esac
    [ "$j" -eq "$code" ] && continue
    w=${W[$j]}
    [ "$j" -lt "$PROG_I" ] && continue   # NAME=value words in front: read above
    # An interpreter's inline code is read by rule_inline_code, not here.
    if [[ $lead =~ $INTERPRETERS_RE ]] && [ "$j" -gt "$PROG_I" ]; then
      case "$lead:$w" in
        python*:-*c|pypy*:-*c|node*:-e|node*:-p|node*:--eval|node*:--print|bun:-e|bun:-p|bun:--eval|bun:--print|perl*:-*[eE]|ruby*:-*e|php*:-r|*awk:-e|*awk:--source) code=$((j + 1)); continue ;;
        python*:-*c?*|perl*:-*[eE]?*|ruby*:-e?*|node*:--eval=*|node*:--print=*|*awk:--source=*) continue ;;
      esac
      if [[ $lead == *awk ]] && [ "$code" -lt 0 ]; then
        case "$w" in -f|-v|-F) j=$((j + 1)); continue ;; -*) continue ;; esac
        code=$j; continue   # awk's program text
      fi
      [ "$lead" = deno ] && [ "${W[$((j - 1))]-}" = eval ] && continue
      # The first plain word is the script file; the words after it go to that script, as they do
      # for 'bash ./x.sh' (a file is out of the guard's reach, new-oq-1). The path itself is read.
      case "$lead:$w" in python*:-m*|pypy*:-m*) script=-2 ;; esac   # a module, not a file: every word stays read
      if [[ $lead != *awk ]] && [ "$lead" != deno ] && [ "$code" -lt 0 ] && [ "$script" -eq -1 ] && [[ $w != -* ]]; then
        case "$lead:${W[$((j - 1))]}" in
          python*:-[mWXQ]|pypy*:-[mWXQ]|node*:-r|node*:--require|node*:--import|node*:--loader|node*:--experimental-loader|bun:-r|bun:--preload|ruby*:-[rI]|perl*:-I|php*:-[cdf]) ;;
          *) code_path_fed "$w" || [ "$w" = "=" ] || script=$j ;;   # /dev/stdin and zsh =( ) are not files the guard leaves alone
        esac
      fi
    fi
    v=$w
    case "$w" in
      -*=*) v=${w#*=} ;;
      -*) continue ;;
      *) is_assignment "$w" && v=${w#*=} ;;
    esac
    live=0
    case "$W_DOLS $W_GLOBS" in *" $j "*) live=1 ;; esac
    if [[ $v =~ ^\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?$ ]]; then
      case "$CMD_SPACED" in *" ${BASH_REMATCH[1]} "*)
        refuse "$UNKNOWN_MSG An argument expands to text that can name a protected command. $UNKNOWN_FIX"
        return 1 ;;
      esac
    fi
    if text_runs_guarded "$v" "$mode"; then
      refuse "$UNKNOWN_MSG This is a program the guard does not know, and it is handed an argument, which names gh, git, orca, claude, pmset, wrangler, vercel or osascript. $UNKNOWN_FIX"
      return 1
    fi
    # Ordinary programs receive data arguments. Hold opaque arguments for launchers, shell
    # programs and command consumers, or when the argument itself points at a protected tool.
    if { [ "$mode" = names ] || [ "$j" -eq "$script" ]; } && word_unreadable "$v" "$live"; then
      refuse "$UNKNOWN_MSG This is a program the guard does not know, and it is handed an argument, which the shell makes after the guard reads it (a variable this line sets, a command, a glob or braces), so it may run gh, git, orca or claude. $UNKNOWN_FIX"
      return 1
    fi
    [ "$j" -eq "$script" ] && break
  done
  return 0
}

# Session 43 (KIT-134, S1): an interpreter's inline code (python -c, node -e/-p, perl -e/-E, ruby
# -e, php -r, bun -e, deno eval, awk's program text, or literal text fed to its standard input when
# it has no script file) may not hold a way to start a program, or to reach a name the guard cannot
# read. Ordinary code (json.load, print, os.stat) stays allowed.
PY_RUN_RE='(^|[^A-Za-z_])(system|exec[a-z]*|eval|fork[a-z]*|pty|getattr|breakpoint)([^A-Za-z0-9_]|$)|popen|spawn|subprocess|__import__|importlib|__builtins__|__dict__|__class__|__globals__|__subclasses__|ctypes|runpy|(^|[^A-Za-z_])(globals|vars)[[:space:]]*\('
JS_RUN_RE='child_process|process\.binding|_linkedBinding|dlopen|(^|[^A-Za-z0-9_$])(eval|vm|exec[A-Za-z]*|spawn[A-Za-z]*|fork)([^A-Za-z0-9_$]|$)|Function|constructor|globalThis|global\[|mainModule|_load|import[[:space:]]*\(|Reflect|worker_threads|Deno\.(run|Command)|Bun\.(spawn|\$)|\$`'
PL_RUN_RE='(^|[^A-Za-z_])(system|exec|qx|eval|fork|syscall|do)([^A-Za-z0-9_]|$)|`|IPC::|open[^;]*\||readpipe|pipe'
RB_RUN_RE='(^|[^A-Za-z_])(system|exec|spawn|eval|send|__send__|public_send|fork|syscall|instance_eval|class_eval|instance_exec|method|load|require)([^A-Za-z0-9_]|$)|`|%x|popen|Open3|Process|Kernel|PTY|IO\.'
PHP_RUN_RE='system|exec|passthru|popen|proc_open|pcntl|eval|assert|`|call_user_func|create_function|include|require|\$[A-Za-z_]*[[:space:]]*\('
AWK_RUN_RE='system|getline|[^|]\|[^|]|^\|[^|]|[^|]\|$'
AWK_FILTER_RE='^[[:space:]]*/([^/\\]|\\.)*/([[:space:]]*(\|\||&&)[[:space:]]*/([^/\\]|\\.)*/)*[[:space:]]*$'
rule_inline_code() {
  local lead lang j w n=${#W[@]} stdin=1 re file=0 feed=0
  local -a code=() ci=()
  tool_args '//none//'
  [ "$PROG_I" -ge 0 ] || return 0
  lead=$(lower "${PROG##*/}")
  [[ $lead =~ $INTERPRETERS_RE ]] || return 0
  case "$lead" in python*|pypy*) lang=py ;; node*|bun|deno) lang=js ;; perl*) lang=pl ;; ruby*) lang=rb ;; php*) lang=php ;; *) lang=awk ;; esac
  # code holds the code on the line, ci the place in W of each piece (for rule 5 below).
  for ((j = PROG_I + 1; j < n; j++)); do
    case "$RED_TARGETS" in *" $j "*) continue ;; esac
    w=${W[$j]}
    case "$lang:$w" in
      py:-*c|js:-e|js:-p|js:--eval|js:--print|pl:-*[eE]|rb:-*e|php:-r|awk:-e|awk:--source) code+=("${W[$((j + 1))]-}"); ci+=($((j + 1))); j=$((j + 1)); stdin=0; continue ;;
      py:-*c?*) code+=("${w#*c}"); ci+=("$j"); stdin=0; continue ;;
      pl:-*[eE]?*) code+=("${w#*[eE]}"); ci+=("$j"); stdin=0; continue ;;
      rb:-e?*) code+=("${w#-e}"); ci+=("$j"); stdin=0; continue ;;
      js:--eval=*|js:--print=*|awk:--source=*) code+=("${w#*=}"); ci+=("$j"); stdin=0; continue ;;
      py:-[WXm]|js:-r|js:--require|js:--import|js:--loader|pl:-[IMm]|rb:-[Ir]|php:-[cdz]|awk:-[vF])
        # A module loaded from standard input (node -r /dev/stdin) runs the text fed to the command.
        case "$lang:$w" in js:*|rb:-r) code_path_fed "${W[$((j + 1))]-}" && feed=1 ;; esac
        j=$((j + 1)); continue ;;
      awk:-f) if code_path_fed "${W[$((j + 1))]-}"; then feed=1; else file=1; fi; stdin=0; j=$((j + 1)); continue ;;
      *:-) break ;;   # the script is standard input
      *:-*) continue ;;
    esac
    if [ "$lang" = awk ]; then
      [ "$stdin" -eq 1 ] && [ "${#code[@]}" -eq 0 ] && { code+=("$w"); ci+=("$j"); }
      stdin=0; break
    fi
    if [ "$lang" = js ] && [ "$lead" = deno ] && [ "$w" = eval ]; then code+=("${W[$((j + 1))]-}"); ci+=($((j + 1))); stdin=0; break; fi
    # A script path that names an open file (/dev/stdin, /dev/fd/0) reads the code fed to it, and
    # zsh's =( ) (the word '=' before its group) is a file another command writes.
    if code_path_fed "$w" || [ "$w" = "=" ]; then break; fi
    case "$lead:$w" in deno:run|deno:repl|bun:run|bun:x|bun:test|bun:install|bun:add) ;; *) stdin=0; file=1; break ;; esac   # a script file
  done
  # A <( ) and neither a script file nor code on the line: the code may be that command's output,
  # which the guard cannot read. (awk '{print $1}' <(sort a) reads it as data.)
  if [ "$W_PROCSUB" -eq 1 ] && [ "$file" -eq 0 ] && [ "${#code[@]}" -eq 0 ]; then
    refuse "Rule: the guard reads every command a command would run (decision 36, decision 98). This interpreter may run the output of a <( ) as its code, which the guard cannot read, so it could run gh, git, orca or claude. Instead: put the code in a script file."
    return 1
  fi
  # Code on the line made after the guard reads it: a variable this line sets, or a command's
  # output ("$X", "$(printf ...)"). Globs and braces are code here, not file names.
  for ((j = 0; j < ${#ci[@]}; j++)); do
    case "$W_DOLS $W_DQDOLS" in *" ${ci[$j]} "*) ;; *) continue ;; esac
    w=${code[$j]}
    if word_unreadable "x${w//[*?[\{]/_}" 1; then
      refuse "Rule: the guard reads every command a command would run (decision 36, decision 98). This interpreter code is made after the guard reads it (a variable this line sets, or a command's output), so it could run gh, git, orca or claude. Instead: write the code out in full, or put it in a script file."
      return 1
    fi
  done
  if [ "$stdin" -eq 1 ] || [ "$feed" -eq 1 ]; then
    [ -n "$W_HSTR" ] && code+=("$W_HSTR")
    [ "$W_HEREDOC" -eq 1 ] && code+=("$STDIN_TEXT")
    [ "$W_PIPED" -eq 1 ] && code+=("$LAST_TEXT")
  fi
  case "$lang" in py) re=$PY_RUN_RE ;; js) re=$JS_RUN_RE ;; pl) re=$PL_RUN_RE ;; rb) re=$RB_RUN_RE ;; php) re=$PHP_RUN_RE ;; awk) re=$AWK_RUN_RE ;; esac
  for w in "${code[@]}"; do
    w=${w//$'\n'/ }
    if [ "$lang" = awk ] && [[ $w =~ $AWK_FILTER_RE ]]; then continue; fi
    if [[ $w =~ $re ]]; then
      refuse "Rule: the guard reads every command a command would run (decision 36, decision 98). This interpreter code can start a program or reach a name the guard cannot read, so it could run gh, git, orca or claude. Instead: run that command as a command of its own, or put the code in a script file."
      return 1
    fi
  done
  return 0
}

# Session 43 (KIT-134): launchers that change what the rules read. arch -c clears the environment,
# so the session's handle, before claude, gh or orca (T8). A literal ENV in a line that starts a
# program the guard does not know, whose arguments name a shell (tmux 'sh -i', screen sh -i,
# expect 'spawn sh -i'), or a script whose first line asks for an interactive shell (#!/bin/sh -i),
# may start an interactive shell that reads it (S4).
rule_launcher_env() {
  local j w lead first=""
  tool_args '//none//'
  [ "$PROG_I" -ge 0 ] || return 0
  lead=$(lower "${PROG##*/}")
  for ((j = 0; j < PROG_I; j++)); do
    [ "${W[$j]##*/}" = arch ] || continue
    case " ${W[*]:$((j + 1)):$((PROG_I - j - 1))} " in *" -c "*|*" -"[a-z]*c*" "*)
      case " gh orca claude " in *" $lead "*)
        refuse "Rule: the session's environment tells the guard who runs a command (decision 36). 'arch -c' clears it before $lead. Instead: run $lead without arch -c."
        return 1 ;;
      esac ;;
    esac
  done
  [ "$ENV_SOFT_ANY" -eq 1 ] || [ "$ENV_SOFT_SET" -eq 1 ] || return 0
  case "$PROG" in
    */*)
      w=$PROG; case "$w" in /*) ;; *) w=$CURDIR/$w ;; esac
      if [ -f "$w" ] && [ -r "$w" ]; then
        IFS= read -r first < "$w" || true
        case "$first" in '#!'*)
          if [[ $first =~ [[:space:]]-[A-Za-z]*[is] ]]; then
            refuse "Rule: the guard reads every command a command would run (decision 36). This line sets ENV, and the program starts an interactive shell, which reads the file ENV names. Instead: leave ENV alone, or run the script with bash <path>."
            return 1
          fi ;;
        esac
      fi
      return 0 ;;
  esac
  case "$KNOWN_PROGS" in *" $lead "*) return 0 ;; esac
  for ((j = PROG_I + 1; j < ${#W[@]}; j++)); do
    w=${W[$j]}; w=${w//[;&|()\']/ }
    for w in $w; do
      case " $INTERACTIVE_SHELLS fish csh tcsh " in *" ${w##*/} "*)
        refuse "Rule: the guard reads every command a command would run (decision 36). This line sets ENV, and a program the guard does not know is handed a shell name, which may start interactive and read the file ENV names. Instead: leave ENV alone in this line."
        return 1 ;;
      esac
    done
  done
  return 0
}

codex_read_only() {   # TA holds the words after codex
  case "${TA[0]-}:${TA[1]-}:${#TA[@]}" in
    --help::1|-h::1|--version::1|app-server:--help:2|app-server:-h:2|app-server:--print-startup-config:2) return 0 ;;
  esac
  return 1
}

rule_guard_settings() {
  local word i read=0 key=0 outside=0
  if tool_args codex; then
    codex_read_only && return 0
    for word in "${TA[@]}"; do
      case "$word" in
        --disable|--disable=*|--oss|*features.*hook*|*managed_hooks_only*|*danger-full-access*|*dangerously-bypass-approvals-and-sandbox*)
          refuse "Rule: no session turns off the guard or its managed settings (decision 114). This Codex option can change the guard or its permission settings. Instead: start Codex with the managed settings and omit the override."
          return 1 ;;
      esac
    done
    for ((i = PROG_I + 1; i < ${#W[@]}; i++)); do
      case "$RED_TARGETS" in *" $i "*) continue ;; esac
      case "$W_DOLS $W_DQDOLS $W_GLOBS" in *" $i "*)
        refuse "Rule: no session turns off the guard or its managed settings (decision 114). This Codex startup argument could expand into a settings override. Instead: write out the startup flags. For a configuration check, use 'codex app-server --print-startup-config'."
        return 1 ;;
      esac
    done
  elif tool_args git; then
    git_parse
    if [ "$GSUB" = config ]; then
      for word in "${GARGS[@]}"; do
        case "$word" in
          --get|--get-*|--list|-l|get|list) read=1 ;;
          --global|--system|--file=*|--file|-f|-f?*) outside=1 ;;
          [Cc][Oo][Rr][Ee].[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]) key=1 ;;
        esac
      done
      if [ "$read" -eq 0 ] && [ "${#GARGS[@]}" -gt 1 ]; then
        if [ "$key" -eq 1 ]; then
          refuse "Rule: no session turns off the guard or its hooks (decision 114). Changing core.hooksPath can replace the pre-push hook. Instead: keep the installed hook and ask the owner to make any hook configuration change."
          return 1
        fi
        if [ "$outside" -eq 1 ]; then
          refuse "Rule: changes outside the repository or run state need the owner's approval (decision 114). This Git configuration write may affect files outside the repository. Instead: use repository-local Git config or ask the owner to make the change."
          return 1
        fi
      fi
    fi
    [ "$GSUB" = push ] || return 0
    for word in "${TA[@]}"; do
      case "$word" in
        --no-verify|*core.[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]*)
          refuse "Rule: no session turns off the guard or its hooks (decision 114). This push can skip the pre-push hook. Instead: push your feature branch with the repo's normal hook settings."
          return 1 ;;
      esac
    done
  fi
  return 0
}

rule_privilege() {
  if tool_args sudo || tool_args doas; then
    refuse "Rule: no sudo or privilege escalation by an agent (decision 114). Instead: run the command without elevated privileges, or ask the owner to perform the machine change."
    return 1
  fi
  return 0
}

# Check explicit destinations of shell writes. The managed Codex permission profile and the
# owner's machine-permission rule still cover writes made inside scripts and application tools.
write_destination() {
  local destination=$1 mode=${2-} root state resolved
  case "$destination" in '') return 0 ;; /dev/null) return 0 ;; esac
  if [ "$mode" = literal ]; then
    case "$destination" in '~/'*) destination=${HOME:-}/${destination#'~/'} ;; esac
    root=$(git -C "$ORIG_DIR" rev-parse --show-toplevel 2>/dev/null) || root=""
    # The run state is below the kit's coordinator folder. Profile, plugin and account files
    # live outside it. Resolve symlinks as well as .., including a destination yet to be created.
    state=${ZEROE_AGENTIC_DIR:-${HOME:-}/.zeroe-agentic}/coordinator
    case "$destination" in
      /*) ;;
      *) if [ "$CURDIR_OK" -eq 1 ] && [ "$W_OPTCD" -eq 0 ] && [ "$OPTCD_OUTER" -eq 0 ]; then destination=$CURDIR/$destination; else destination=""; fi ;;
    esac
    [ -n "$destination" ] || destination=/
    resolved=$(/usr/bin/python3 -I -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$destination" 2>/dev/null) || resolved=""
    case "$resolved/" in
      /etc/codex/*|/private/etc/codex/*|*/.claude/plugins/*|*/.claude/settings.json/|*/.claude/settings.local.json/|*/.codex/config.toml/|*/.codex/hooks.json/|*/.git/hooks/pre-push/)
        refuse "Rule: no session edits the guard's installation or settings (decision 114). Instead: propose the change in the kit checkout and have the owner install the reviewed version."
        return 1 ;;
    esac
    [ -n "$root" ] && case "$resolved/" in "$root/"*) return 0 ;; esac
    case "$resolved" in "$state"/run_*/*)
      if is_coordinator && [[ $COORD_RUN =~ ^run_[A-Za-z0-9_]+$ ]] && [ ! -L "$state" ]; then
        case "$resolved" in "$state/$COORD_RUN/"*) return 0 ;; esac
      fi ;;
    esac
  fi
  refuse "Rule: writes outside the repository or run state need the owner's approval (decision 114). Instead: use a literal destination inside the repository or the run's state folder, or ask the owner to perform the outside change."
  return 1
}

rule_file_writes() {
  tool_args '//none//'
  [ "$PROG_I" -ge 0 ] || return 0
  local program=${PROG##*/} i word mode last=-1 end=0 target_flag=0 operand=0
  case "$program" in cp|mv|ln|mkdir|touch|chmod|chown|rm|rmdir|tee|install) ;; *) return 0 ;; esac
  local -a targets=()
  for ((i = PROG_I + 1; i < ${#W[@]}; i++)); do
    case "$RED_TARGETS" in *" $i "*) continue ;; esac
    word=${W[$i]}
    if [ "$end" -eq 0 ]; then
      case "$program:$word" in
        *:--help|*:--version) return 0 ;;
        *:--) end=1; continue ;;
        cp:-t|mv:-t|ln:-t|install:-t|*:\-\-target-directory)
          i=$((i + 1)); targets+=("$i"); target_flag=1; continue ;;
        *:--target-directory=*|cp:-t?*|mv:-t?*|ln:-t?*|install:-t?*)
          case "$word" in --*=*) word=${word#*=} ;; *) word=${word:2} ;; esac
          mode=literal; case "$W_DOLS $W_DQDOLS $W_GLOBS" in *" $i "*) mode= ;; esac
          write_destination "$word" "$mode" || return 1
          target_flag=1
          continue ;;
        *:-*) continue ;;
      esac
    fi
    operand=$((operand + 1))
    case "$program" in
      cp|ln|install) last=$i ;;
      chmod|chown) [ "$operand" -le 1 ] || targets+=("$i") ;;
      *) targets+=("$i") ;;
    esac
  done
  [ "$last" -lt 0 ] || [ "$target_flag" -eq 1 ] || targets+=("$last")
  for i in "${targets[@]}"; do
    mode=literal; case "$W_DOLS $W_DQDOLS $W_GLOBS" in *" $i "*) mode= ;; esac
    write_destination "${W[$i]}" "$mode" || return 1
  done
  return 0
}

# Decision 23: the gstack skill land-and-deploy merges and deploys. Agents never run it.
rule_land_and_deploy_skill() {   # $1 = the skill name
  local name=${1#/}
  name=${name##*:}
  if [ "$name" = land-and-deploy ]; then
    refuse "Rule: never release to production (decision 23). The skill land-and-deploy merges and deploys, so agents never run it. Instead: stop at the open pull request. The coordinator merges into main; a person releases to prod."
    return 1
  fi
  return 0
}

# ---------------------------------------------------------------- driver

# Session 43, security review 4 (R4-B2): a git or gh word joined to a zsh number range
# (main<1-2>:x, prod<1-2>/dev/null) is one word to zsh but a word and redirections to bash, so the
# guard cannot tell which branch it names.
rule_number_range() {
  local a
  [ "$NUMGLOB" -eq 1 ] || return 0
  tool_args git || tool_args gh || return 0
  for a in "${TA[@]}"; do
    if [[ $a =~ [^\<][\<][0-9]*-[0-9]*[\>] ]]; then
      refuse "Rule: never push to main or prod (decisions 21 and 23). In this argument, zsh reads the <n-m> as a number range and bash as a redirection, so the guard cannot tell which branch this names. Instead: write the branch name out, with any redirection after a space."
      return 1
    fi
  done
  return 0
}
RULES="rule_program_name rule_find_exec rule_claude_flags rule_claude_plugin rule_coordinator_settings rule_terminal_handle rule_launchers rule_orca_commands rule_number_range rule_push_to_protected_branch rule_merge_on_protected_branch rule_gh_hidden_commands rule_hidden_addresses rule_pr_merge rule_api_merge rule_comments rule_pr_into_prod rule_release_commands rule_remote_database rule_publish_package rule_github_api_writes rule_disable_sleep rule_hidden_command_words rule_hash_names rule_code_builtins rule_launcher_env rule_shell_env rule_nested_shell rule_inline_code rule_unknown_program"
RULES="$RULES rule_ruleset_writes"   # "Lock prod on GitHub", Part 1
RULES="$RULES rule_real_browser"     # decision 101, KIT-189
RULES="$RULES rule_force_delete"     # KIT-253, wave 0 gap W0-13
RULES="$RULES rule_git_config_env"   # KIT-301
RULES="$RULES rule_privilege rule_guard_settings rule_file_writes"

# Read the whole command once: every word with quotes removed (CMD_WORDS), and whether any word,
# or any part of a quoted word, is the program claude, gh or orca (RUNS_TOOLS). Quoted words are
# split, so "sh -c 'exec claude'" counts, and quotes inside a word are gone, so cla''ude counts.
RUNS_TOOLS=0; CMD_GROUP=0
RUNS_CLAUDE=0   # the same for claude alone, also as claude-code or its versioned binary (fix round 2, R2-B2)
# FOLDER_MOVED (review 13): 1 when the command may change folder anywhere, before or after a
# shell (a loop or a function runs a later cd first): a cd, pushd, popd or chdir word anywhere,
# in a nested script too, or a command of one word that names a folder or a word the shell
# changes later (zsh's auto_cd runs '/dev' as cd /dev). The guard follows cd only roughly
# (not into ( ), popd, zsh's cd old new or CDPATH), so a script path relative to the folder is
# trusted only when the command changes folder nowhere. Review 15: also a program that runs a
# command in another folder (find -execdir, env -C ...), and any cd the guard follows at any depth
# (track_cd).
FOLDER_MOVED=0
# Round 6 (QA B-4): one cd or pushd, at the top level, as a command of its own (cd <word>), to a
# plain folder that exists and is not /dev, /proc or under them, once both are followed to their
# real place, does not move the folder for the guard: a later relative script path is checked in
# the folder the command starts in and in that one, so whichever the shell is in, it is checked.
# Not when the line names CDPATH or cdable_vars in any spelling (they send cd elsewhere), nor for a
# second cd, a cd with an option, a $, a glob, a brace or a ~name, or a cd inside a body.
ORIG_DIR=""; PLAIN_CD_N=0; PLAIN_CD_DIR=""; PLAIN_CD_WORD=""; PLAIN_CD_OFF=0
plain_cd_at() {   # $1 = place in TOKENS of a cd word, $2 = words in its command so far. 0 when it is the plain cd.
  local t=${TOKENS[$1]} next=${TOKENS[$(($1 + 1))]-} after=${TOKENS[$(($1 + 2))]-} d norm phys
  [ "$PLAIN_CD_OFF" -eq 0 ] && [ "$2" -eq 1 ] || return 1
  case "$t" in cd|pushd) ;; *) return 1 ;; esac
  [ -z "$after" ] || [ "$after" = "$SEP" ] || return 1
  case "$next" in ""|-*|"$SEP") return 1 ;; esac
  plain_word "$next" || return 1
  [ "$PLAIN_CD_N" -eq 0 ] || return 1
  case "$next" in '~/'*) d=${HOME:-}/${next#'~/'} ;; /*) d=$next ;; *) d=$ORIG_DIR/$next ;; esac
  [ "$CURDIR_OK" -eq 1 ] && [ -d "$d" ] || return 1
  phys=$(cd -P "$d" 2>/dev/null && pwd -P) || return 1
  for norm in "$d" "$phys"; do
    case "$norm/" in /dev/*|/proc/*|/private/dev/*|/private/proc/*) return 1 ;; esac
  done
  PLAIN_CD_N=1; PLAIN_CD_DIR=$phys; PLAIN_CD_WORD=$next
  return 0
}
# folder_option, uses W (session 43, A5a): 0 when the command runs in another folder through an
# option: find -execdir and -okdir, env -C and --chdir, sudo -D and --chdir, yarn's and bun's
# --cwd, pnpm's -C and --dir, npm's -C and --prefix (review 15's list). A relative script path in
# it, or in anything it runs (OPTCD_OUTER), is then read as a path in a folder the guard does not
# follow. Wrappers count by their last path part, as in _tool_args.
W_OPTCD=0; OPTCD_OUTER=0
# without_subs, $1 = a word (session 43, A5b): sets NO_SUBS to the word with each $( ) and backtick
# body taken out. Such a body runs in a subshell, so a cd in it never moves the outer shell.
NO_SUBS=""
without_subs() {
  local w=$1 p=0 out=""
  while [ "$p" -lt "${#w}" ]; do
    if [ "${w:p:2}" = '$(' ]; then dq_sub_body "$w" $((p + 2)) paren; p=$DQ_END; continue; fi
    if [ "${w:p:1}" = '`' ]; then dq_sub_body "$w" $((p + 1)) tick; p=$DQ_END; continue; fi
    out+=${w:p:1}; p=$((p + 1))
  done
  NO_SUBS=$out
}
folder_option() {
  local t segw=" " r=1
  shopt -s nocasematch
  for t in "${W[@]}"; do
    case "$t" in
      -execdir|-okdir|--chdir|--chdir=*|--cwd|--cwd=*) r=0; break ;;
      --dir|--dir=*) case "$segw" in *" pnpm "*) r=0; break ;; esac ;;
      --prefix|--prefix=*) case "$segw" in *" npm "*) r=0; break ;; esac ;;
      --*) ;;
      -*C*) case "$segw" in *" env "*|*" pnpm "*|*" npm "*) r=0; break ;; esac ;;
      -*D*) case "$segw" in *" sudo "*) r=0; break ;; esac ;;
    esac
    case "${t##*/}" in env) segw+="env " ;; sudo) segw+="sudo " ;; pnpm) segw+="pnpm " ;; npm) segw+="npm " ;; esac
  done
  shopt -u nocasematch
  return "$r"
}
scan_whole_command() {
  local t part segn=0 seg1="" d segw=" " ti=-1 lc
  tokenize_all "$CMD"
  for t in "${TOKENS[@]}"; do
    lc=${t//_/}
    case "$lc" in *[Cc][Dd][Pp][Aa][Tt][Hh]*|*[Cc][Dd][Aa][Bb][Ll][Ee]*) PLAIN_CD_OFF=1 ;; esac
  done
  CMD_GROUP=$TOK_GROUP   # a glob group anywhere in the command (see tokenize), kept for rule_orca_binding
  CMD_WORDS=""; CMD_SPACED=" "; RUNS_TOOLS=0; RUNS_CLAUDE=0
  set -f
  for t in "${TOKENS[@]}" "$SEP"; do
    ti=$((ti + 1))
    if [ "$t" = "$SEP" ]; then
      if [ "$segn" -eq 1 ]; then
        d=$seg1
        # A closing backtick leaves a '$' on its body's last word (x=`date` leaves date$): that '$'
        # is not the shell's (QA review 15 N4).
        case "$TOK_TSEP" in *" $ti "*) case "$d" in ?*'$') d=${d%'$'} ;; esac ;; esac
        case "$d" in *['$`*?[{~']*) FOLDER_MOVED=1 ;; esac
        case "$d" in '~'|'~/'*) d=${HOME:-}${d#'~'} ;; /*) ;; *) d=$CURDIR/$d ;; esac
        [ -d "$d" ] && FOLDER_MOVED=1
      fi
      segn=0; seg1=""; segw=" "; CMD_WORDS+="; "; continue
    fi
    CMD_WORDS+="$t "
    # CMD_WORDS splits a value with a space: a variable set to one that may name a guarded program
    # is marked for var_tainted (X='env gh'; mytool $X).
    case "$t" in *[[:space:]]*)
      if { [ "$segn" -eq 0 ] || case "$seg1" in export|declare|typeset|local|readonly) true ;; *) false ;; esac; } &&
        is_assignment "${t%%[[:space:]]*}" && text_runs_guarded "${t#*=}" names; then CMD_SPACED+="${t%%[+=[]*} "; fi ;;
    esac
    case "$t" in
      if|then|else|elif|do|while|until|'!'|'{'|time|done|fi|esac|'}') ;;
      *) if [ "$segn" -eq 0 ] && is_assignment "$t"; then :; else segn=$((segn + 1)); [ "$segn" -eq 1 ] && seg1=$t; fi ;;
    esac
    # A cd anywhere in the word, also joined to ; or ( inside a quoted -c or eval body (review 14).
    # Session 43 (A5b): not in a double-quoted $( ) body, which runs in a subshell, so its cd never
    # reaches the outer shell; check_nested follows it inside the body.
    if [[ $t =~ (^|[^A-Za-z0-9_.-])(cd|pushd|popd|chdir)([^A-Za-z0-9_.-]|$) ]]; then
      case "$TOK_INSUB" in *" $ti "*) ;; *)
        without_subs "$t"
        [[ $NO_SUBS =~ (^|[^A-Za-z0-9_.-])(cd|pushd|popd|chdir)([^A-Za-z0-9_.-]|$) ]] && { plain_cd_at "$ti" "$segn" || FOLDER_MOVED=1; } ;;
      esac
    fi
    # Review 15: an option that runs the command in another folder (find -execdir, env -C, yarn
    # --cwd...). Session 43 (A5a): it moves only its own command, and what that command runs, so
    # check_command reads it per command (folder_option), not here for the whole line.
    for part in $t; do
      shopt -s nocasematch; case "${part##*/}" in claude|gh|orca) RUNS_TOOLS=1 ;; esac
      case "${part##*/}" in claude|claude-code|claude@*|claude-code@*) RUNS_CLAUDE=1 ;; esac
      case "$part" in */claude/versions/*) RUNS_CLAUDE=1 ;; esac
      shopt -u nocasematch
    done
  done
  CMD_WORDS=${CMD_WORDS%'; '}
  set +f
}

check_command() {   # $1 = command text
  local toks i n rule w target gsep gcut tsep globat dolat twrite=0 wnext=0 k=0 hsnext=0 fmoved ltext
  local destination_mode joined_write='^[0-9]*<?>{1,2}([^<>|&].*)$'
  local -a subs at
  tokenize "$1"
  [ "$TOK_GROUP" -eq 1 ] && CMD_GROUP=1   # a group in a nested shell or eval body counts too (QA and security review 6); never lowered
  # Session 43 (KIT-134): where the shell and the guard could disagree on the line's shape.
  if [ "$TOK_HDOPEN" -eq 1 ]; then
    refuse "Rule: the guard reads every command a command would run (decision 36). This heredoc has no end line, so the guard cannot be sure where its text ends and the commands start again. Instead: end the heredoc with its end word on a line of its own."
    deny "$REASON"
  fi
  if [ "$HD_BAD" -eq 1 ]; then
    refuse "Rule: the guard reads every command a command would run (decision 36). A heredoc's end word here is one the guard cannot read the way the shell does (\$'EOF', \$\"EOF\", or no end word), so it cannot tell where the text ends and the commands start again. Instead: use a plain end word, such as <<'EOF'."
    deny "$REASON"
  fi
  if [ "$TOK_CASEDQ" -eq 1 ]; then
    refuse "Rule: the guard reads every command a command would run (decision 36). A case inside a double-quoted \$( ) has a ) the guard cannot match the way the shell does. Instead: put the case in a script file, or outside the quotes."
    deny "$REASON"
  fi
  STDIN_TEXT+=$TOK_HDTEXT
  toks=("${TOKENS[@]}"); gsep=$TOK_GSEP; gcut=$TOK_GCUT; tsep=$TOK_TSEP; globat=$TOK_GLOBAT; dolat=$TOK_DOLAT; local dqdolat=$TOK_DQDOLAT
  subs=("${TOK_SUBS[@]}"); at=("${TOK_SUBAT[@]}")
  n=${#toks[@]}
  W=(); RED_TARGETS=" "; W_GLOBS=" "; W_DOLS=" "; W_DQDOLS=" "; target=0; W_GROUP=0
  for ((i = 0; i <= n; i++)); do
    if [ "$i" -lt "$n" ] && [ "${toks[$i]}" != "$SEP" ]; then
      w=${toks[$i]}
      case "$w" in
        [0-9]*[\<\>]*|[\<\>]*)   # drop redirections such as 2>&1; a bare one ('<', '2>') takes the next word as its target
          # Session 43: what this command reads on its standard input, for the backstop.
          case "$w" in
            *'<<<') hsnext=1 ;;
            *'<<<'?*) W_HSTR+=${w#*<<<}$'\n' ;;
            *'<<'*) W_HEREDOC=1 ;;
          esac
          if [[ $w =~ ^[0-9]*(\<|\>|\>\>|\<\<\<|\<\>|\>\|)$ ]]; then
            target=1; twrite=0; wnext=0; case "$w" in *'>'*) twrite=1 ;; esac
            # A bare < or > right before the group's SEP is a <( ) or >( ): a file another command writes.
            case "$w" in '<'|'>') { [ $((i + 1)) -ge "$n" ] || [ "${toks[$((i + 1))]}" = "$SEP" ]; } && W_PROCSUB=1 ;; esac
          else
            target=0   # a joined redirection carries its own target, so the next word is no target
            case "$w" in *'>'*) settings_write_check "$w" ;; esac   # >file, 2>>file
            if [[ $w =~ $joined_write ]]; then
              destination_mode=literal
              case "$globat $dolat $dqdolat" in *" $i "*) destination_mode= ;; esac
              write_destination "${BASH_REMATCH[1]%>}" "$destination_mode" || deny "$REASON"
            fi
            # Fix round 2 (security reviews 2 and 3): tokenize keeps </dev/null> or 2>/dev/null> whole
            # now, and its last '>' may take the next word as where the shell writes. Only the
            # settings-file write check reads that word; it is not marked a target as main never did,
            # so the rules that skip targets still read it (bash 0a'>' -c '...').
            wnext=0; case "$w" in *'>') wnext=1 ;; esac
          fi ;;
        *)
          [ "$hsnext" -eq 1 ] && W_HSTR+=$w$'\n'
          hsnext=0
          [ "$target" -eq 1 ] && RED_TARGETS+="${#W[@]} "
          if [ "$target" -eq 1 ] && [ "$twrite" -eq 1 ]; then
            settings_write_check "$w"
            destination_mode=literal
            case "$globat $dolat $dqdolat" in *" $i "*) destination_mode= ;; esac
            write_destination "$w" "$destination_mode" || deny "$REASON"
          fi
          if [ "$wnext" -eq 1 ]; then
            settings_write_check "$w"
            destination_mode=literal
            case "$globat $dolat $dqdolat" in *" $i "*) destination_mode= ;; esac
            write_destination "$w" "$destination_mode" || deny "$REASON"
          fi
          case "$globat" in *" $i "*) W_GLOBS+="${#W[@]} " ;; esac
          case "$dolat" in *" $i "*) W_DOLS+="${#W[@]} " ;; esac
          case "$dqdolat" in *" $i "*) W_DQDOLS+="${#W[@]} " ;; esac
          # zsh's =( ): the word '=' right before a group's SEP is a file another command writes.
          if [ "$w" = "=" ] && { [ $((i + 1)) -ge "$n" ] || [ "${toks[$((i + 1))]}" = "$SEP" ]; }; then W_PROCSUB=1; fi
          target=0; wnext=0; W+=("$w") ;;
      esac
      continue
    fi
    target=0; wnext=0
    # Review 15: each $( ) or backtick body cut out of a double-quoted word in this command is read
    # as a command of its own. It runs in a subshell, so check_nested puts the folder and branch
    # back after it, and later commands are read as main read them.
    while [ "$k" -lt "${#subs[@]}" ] && { [ "${at[$k]}" -le "$i" ] || [ "$i" -ge "$n" ]; }; do
      # Session 43 (A5b): a cd in the body moves only the subshell, so FOLDER_MOVED is put back too.
      # Its standard input is the outer shell's, not the text of an echo before it.
      fmoved=$FOLDER_MOVED; ltext=$LAST_TEXT; LAST_TEXT=""
      [ -n "${subs[$k]}" ] && check_nested "${subs[$k]}"
      FOLDER_MOVED=$fmoved; LAST_TEXT=$ltext
      k=$((k + 1))
    done
    [ "${#W[@]}" -gt 0 ] || continue
    # W_GROUP: this command ends at a ( ) glob group; W_GCUT: the group cuts its last word (review 11)
    W_GROUP=0; W_GCUT=0
    case "$gsep" in *" $i "*) W_GROUP=1 ;; esac
    case "$gcut" in *" $i "*) W_GCUT=1 ;; esac
    # A one-word backtick body (x=`date`) is the program alone: the '$' tokenize put on it at the
    # closing backtick is not part of its name (QA review 15 N4). A longer body keeps it, and so does
    # any body in a line main's guard read (round 6, QA B-5, security review 16): main refused the
    # unreadable program there, as in x=`date`; claude -p hi and x=`cd`; git merge feature.
    case "$tsep" in *" $i "*) [ "${#W[@]}" -eq 1 ] && [ "$MAIN_FAST" -eq 1 ] && case "${W[0]}" in ?*'$') W[0]=${W[0]%'$'} ;; esac ;; esac
    track_cd
    W_OPTCD=0; folder_option && W_OPTCD=1
    W_PIPED=0; [ -n "$LAST_TEXT" ] && W_PIPED=1
    for rule in $RULES; do
      "$rule" || deny "$REASON"
    done
    track_checkout
    # Session 43: the words of an echo, printf or print, which a command after it may read on its
    # standard input. The guard does not know which separator came between them, so it takes the
    # stricter view: any next command may read them.
    LAST_TEXT=""
    case "${W[0]##*/}" in echo|printf|print)
      for w in "${W[@]:1}"; do [ "$w" = '$' ] || LAST_TEXT+="$w "; done ;;   # a lone $ marks a cut-out backtick body
    esac
    case "$tsep" in *" $i "*) LAST_TEXT="" ;; esac   # cut at a backtick body, which is no pipe
    W=(); RED_TARGETS=" "; W_GLOBS=" "; W_DOLS=" "; W_DQDOLS=" "; W_GROUP=0; W_GCUT=0; W_HSTR=""; W_HEREDOC=0; W_PROCSUB=0; hsnext=0
  done
}

# The gates. hooks/hooks.json ran the guard on every Bash command, so the guard decides here which
# commands its rules need to read. These are the words the rules act on. They are looked for in
# the command as typed and in a copy with shell quoting removed (UNQUOTED), so g''h, "gh", \gh and
# cla''ude read as gh and claude, and without regard to case. A command with none of them is
# allowed at once, without starting git, gh or orca.
unquote_copy() {   # $1 = command text. Sets UNQUOTED.
  local u=$1
  u=${u//\\$'\n'/}                                              # a backslash-newline joins the lines (security review 8)
  u=${u//\$\'/}; u=${u//\$\"/}                                   # $'...' and $"..."
  u=${u//\'/}; u=${u//\"/}; u=${u//\\/}; u=${u//\`/}             # quotes, backslashes, backticks
  u=${u//$'\n'/ }; u=${u//$'\t'/ }; u=${u//$'\r'/ }              # line breaks and tabs become spaces
  while [[ $u == *"  "* ]]; do u=${u//  / }; done                 # runs of spaces become one
  UNQUOTED=$u
}
needs_guard() {   # $1 = text. 0 when it holds a word the rules act on.
  local r=1
  main_gate "$1" && r=0
  shopt -s nocasematch
  case "$1" in
    *codex*|*sudo*|*doas*|*'>'*|\
    *"\$'"*'\'*|*bash*|*zsh*|*ksh*|*dash*|*csh*|*fish*|*source*|*hash*|\
    *BASH_ENV*|*PS4*|*ZDOTDIR*|*PROMPT_COMMAND*|*SHELLOPTS*|*BASHOPTS*|*orchestration*|*automations*|*coordinator-settings*)
      # A $'...' escape can spell any of the words above ($'\157rca' is orca), and a shell can
      # read commands from a pipe or its environment, so these always go to the rules (security
      # and QA review 9, review 11).
      r=0 ;;
  esac
  # Decision 101 (KIT-189): the words rule_real_browser acts on.
  case "$1" in
    *remote-debugging*|*cdp-endpoint*|*cookie-import*|*browser-cookies*|*pair-agent*|*ngrok*|*browse*|\
    *"Application Support"*|*chromium-profile*|*google-chrome*|*.config/chromium*|*microsoft-edge*|*BraveSoftware*) r=0 ;;
  esac
  # sh as a word of its own (sh, /bin/sh, | sh), not inside a name such as push.sh or fish, and
  # script, which starts a shell (review 13).
  [[ " $1 " =~ [^A-Za-z0-9_.-](sh|script)[^A-Za-z0-9_.-] ]] && r=0
  [[ " $1 " =~ [^A-Za-z0-9_.-](cp|mv|ln|mkdir|touch|chmod|chown|rm|rmdir|tee|install)[^A-Za-z0-9_.-] ]] && r=0
  # '.' as a command (. file, | . /dev/stdin), and ENV as a variable's own name (review 11).
  [[ " $1 " =~ (^|[^A-Za-z0-9_./~-])\.[[:space:]] ]] && r=0
  # A word the shell may change later can spell any program or word above (orc#a, orc(a), cl?ude,
  # ~o, =orca), so a letter next to a glob, group or zsh sign, or a word that starts with ~name or
  # =name, goes to the rules too (review 11).
  local re2='[A-Za-z0-9_][#^~(*?{}]|[#^~(*?{}][A-Za-z0-9_]|[][][A-Za-z0-9_]|[A-Za-z0-9_][][]|(^|[[:space:];&|(!])[~=][A-Za-z]'
  [[ $1 =~ $re2 ]] && r=0
  shopt -u nocasematch
  [[ " $1 " =~ [^A-Za-z0-9_]ENV(\+?=|[[:space:]]) ]] && r=0
  shopt -s nocasematch
  # A program after a pipe named by a pattern or a variable (| /bin/s?, | b${X}h) could be a shell.
  local re='\|[[:space:]]*[^[:space:]|;&]*[][?*{}$`]'
  [[ $1 =~ $re ]] && r=0
  # Session 43 (KIT-134): an expansion that comes out empty splits a word without a sign the list
  # above looks for (gh pr mer$()ge, cla$Z''ude, git p$@ush), and the shell runs the joined word.
  # So any $ the shell may expand sends the line to the rules, which read such a word as unknown.
  # With $2 = before43 this clause is skipped: the answer is then main's and #121's fast path.
  re='\$[^[:space:]"'\'']'
  [ "${2-}" = before43 ] || { [[ $1 =~ $re ]] && r=0; }
  # KIT-253: the words rule_force_delete acts on (git branch, git worktree, orca worktree rm). Not
  # part of main's and #121's own fast path, so FAST_BEFORE43 keeps those lines' answers.
  # KIT-256 adds update-ref and a git alias set on the line (-c alias.x=..., --config-env); KIT-301
  # checkout and switch (-B, -C), git config, and GIT_CONFIG_* (config covers both).
  [ "${2-}" = before43 ] || case "$1" in *branch*|*worktree*|*update-ref*|*alias*|*config*|*checkout*|*switch*) r=0 ;; esac
  # KIT-184 (session 132): the words of a re-run, 'gh run rerun' and its API addresses (rerun,
  # rerun-failed-jobs, rerequest), which rule_release_commands refuses; kept off main's fast path too.
  [ "${2-}" = before43 ] || case "$1" in *rerun*|*rerequest*) r=0 ;; esac
  # Session 136: 'dispatches', the word of a workflow or repository dispatch through the API, which
  # rule_release_commands reads (gh -R o/r api ... holds no 'gh api'). The deployment addresses and
  # mutations hold 'deploy', which is on the list above.
  [ "${2-}" = before43 ] || case "$1" in *dispatches*) r=0 ;; esac
  shopt -u nocasematch
  return "$r"
}

# MAIN_FAST (round 6, security review 16): 1 when the line holds none of the words main's guard
# (d24e7e3) sent to its rules, so main allowed it at once. Only there may check_command drop the '$'
# a closing backtick leaves on a one-word body: where main read the line, it refused that word.
MAIN_FAST=0
# FAST_BEFORE43: 1 when main's and #121's own fast path (needs_guard without session 43's '$'
# clause) allowed the line at once. rule_program_name keeps those lines' variable programs allowed.
FAST_BEFORE43=0
main_gate() {   # $1 = text. 0 when it holds a word main's needs_guard acted on.
  local r=1
  shopt -s nocasematch
  case "$1" in
    *push*|*merge*|*deploy*|*publish*|*promote*|*release*|*pmset*|*vercel*|*wrangler*d1*|*run*remote*|*run*prod*|\
    *"gh api"*|*"gh pr create"*|*"gh workflow"*|*gh*comment*|*gh*review*|*gh*alias*|*api.github.com*|*graphql*|\
    *ORCA_*|*orca*|*claude*|*"env -"*|*"exec -"*|*unset*|*export*|*declare*|*typeset*|*osascript*|*"open "*|\
    *curl*|*wget*|*"http "*|*"https "*|*"xh "*)
      r=0 ;;
  esac
  shopt -u nocasematch
  return "$r"
}

INPUT=""
IFS= read -r -d '' INPUT || true
US=$'\x1f'
FIELDS=$("$JQ" -j --arg us "$US" '((.tool_name // "") | tostring) + $us + ((.cwd // "") | tostring) + $us
  + ((if .tool_name == "Skill" then .tool_input.skill else .tool_input.command end // "") | tostring)' <<<"$INPUT") || exit 1
TOOL=${FIELDS%%"$US"*}; FIELDS=${FIELDS#*"$US"}
CWD=${FIELDS%%"$US"*}; ARG=${FIELDS#*"$US"}

case "$TOOL" in
  Bash)
    CMD=$ARG
    unquote_copy "$CMD"
    if ! needs_guard "$CMD" && ! needs_guard "$UNQUOTED"; then exit 0; fi   # the fast path
    CURDIR=$(cd "${CWD:-.}" 2>/dev/null && pwd -P) || { CURDIR=$PWD; CURDIR_OK=0; }
    ORIG_DIR=$CURDIR
    if ! main_gate "$CMD" && ! main_gate "$UNQUOTED"; then MAIN_FAST=1; fi
    if ! needs_guard "$CMD" before43 && ! needs_guard "$UNQUOTED" before43; then FAST_BEFORE43=1; fi
    scan_whole_command
    scan_env_names
    scan_env_mentions
    rule_orca_variables || deny "$REASON"
    rule_claude_env || deny "$REASON"
    check_command "$CMD"
    # KIT-471: GIT_CONFIG_* set anywhere in the command (a nested body after the git included) and
    # git run anywhere in it.
    if [ "$GITCFG_SET" -eq 1 ] && [ "$GITCFG_GIT" -eq 1 ]; then git_config_env_refuse || deny "$REASON"; fi
    # Review 14, 15: a variable whose name the guard cannot read, set anywhere, also inside a -c or
    # eval body. rule_shell_env refuses it in the command that sets it; this is the backstop.
    if [ "$ENV_UNREAD" -eq 1 ]; then
      refuse "Rule: the guard reads every command a command would run (decision 36). BASH_ENV, ENV, PS4, ZDOTDIR, PROMPT_COMMAND, SHELLOPTS and BASHOPTS make a shell run code from its environment, which the guard never reads. This command sets a variable whose name the guard cannot read ({A,B}_ENV, A\${X}B, a nameref), so it may be one of them. Instead: spell every variable name out."
      deny "$REASON"
    fi
    ;;
  Skill)
    rule_land_and_deploy_skill "$ARG" || deny "$REASON"
    ;;
esac
exit 0
