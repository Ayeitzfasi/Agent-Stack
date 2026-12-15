#!/bin/bash
# Shared by run-checks, cleanup-check and trial-merge, which source it. It is not run on its own.
#
#   real_path <path>
#       Prints the path with every link resolved.
#
#   spec_in_run <spec file> <state folder> <task id>
#       Returns 0 when the spec file exists inside <state folder>/specs/, the only place the
#       coordinator writes a task's spec; otherwise it says why on stderr and returns 1. The
#       check commands come only from there, never from a worker.
#
#   workspace_in_root <state.json text> <workspace>
#       Prints the workspace's real path when it is a folder inside settings.workspaces_root
#       (default ~/orca/workspaces, the folder Orca makes workspaces in). Otherwise it says why
#       on stderr and returns 1. One home for this check, so the two scripts cannot drift apart.
#
#   repo_config_runs_nothing <folder>
#       Returns 0 when the repo's own config, as git reads it in <folder> (its shared config,
#       the files it includes, and a workspace's own config.worktree), names no program git could
#       run for a read: filter.* (a clean, smudge or process filter, which git status runs on a
#       file .gitattributes names), diff.<name>.textconv, diff.<name>.command, diff.external,
#       gpg.program, gpg.<format>.program and core.sshCommand; and, for a merge and a commit the
#       coordinator's session runs there (G63), merge.<driver>.driver, core.editor,
#       sequence.editor, core.pager and gpg.ssh.defaultKeyCommand; and, for its fetch and push,
#       credential.*, url.<base>.insteadOf and pushInsteadOf, protocol.*, core.askPass and
#       remote.<name>.receivepack, uploadpack and pushurl, core.alternateRefsCommand, http.* (a
#       proxy that would see the credential), and submodule.recurse and fetch. or
#       push.recurseSubmodules (a nested git in a submodule reads a config this check does not),
#       whatever their value; and hook.* (hooks defined in config).
#       The full list is RUNS_PROGRAM_KEYS below. Otherwise it names the entries on
#       stderr and returns 1, and so it does when git cannot read the config (G98). The user's
#       own ~/.gitconfig and the system's are not read: a worker changes the repo's config from
#       its workspace, not those. core.fsmonitor and core.hooksPath are not refused: safe_git
#       overrides both on the command line, which wins over any config file.
#
#   safe_git <git arguments...>
#       git with core.fsmonitor off, core.hooksPath set to /dev/null and log.showSignature off.
#       A worker's workspace shares the repo's config and hooks, so without these a hook, a file
#       monitor or a gpg.program the worker set up could run when the coordinator's script runs
#       git. When the arguments start with -C <folder>, it first runs repo_config_runs_nothing on
#       that folder and runs no git command when it refuses. A script should call
#       repo_config_runs_nothing itself first too, to report why.
#       A submodule has its own config, which this check does not read, and git status looks
#       inside submodules. So every git status a script runs in a workspace passes
#       --ignore-submodules=all on the command line, which a repo's .gitmodules cannot override.
#       Accepted gap: a worker still running could add a config entry between the check and the
#       git command. Run-checks and cleanup-check run on a finished worker's workspace.

real_path() { python3 -I -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1"; }

spec_in_run() {
  local spec=$1 sdir=$2 task=$3
  if [ -z "$spec" ] || [ ! -f "$spec" ]; then
    echo "task $task has no spec file the coordinator wrote" >&2; return 1
  fi
  case "$(real_path "$spec")" in
    "$(real_path "$sdir/specs")"/*) return 0 ;;
    *) echo "the spec file of task $task is not in $sdir/specs" >&2; return 1 ;;
  esac
}

workspace_in_root() {
  local state=$1 ws=$2 root ws_real root_real jq_bin
  jq_bin=$(command -v jq || echo /usr/bin/jq)
  root=$("$jq_bin" -r '.settings.workspaces_root // empty' <<<"$state")
  [ -n "$root" ] || root="$HOME/orca/workspaces"
  case "$root" in "~/"*) root="$HOME/${root#\~/}" ;; esac
  if [ -z "$ws" ] || [ ! -d "$ws" ]; then
    echo "the workspace is not there: ${ws:-none recorded}" >&2
    return 1
  fi
  ws_real=$(real_path "$ws") || return 1
  root_real=$(real_path "$root") || return 1
  case "$ws_real" in
    "$root_real"/?*) printf '%s\n' "$ws_real" ;;
    *) echo "the workspace $ws is outside the Orca workspaces root $root" >&2; return 1 ;;
  esac
}

SAFE_GIT_OPTS=(-c core.fsmonitor=false -c core.hooksPath=/dev/null -c log.showSignature=false)
# Config entries that name a program git can run, or send git somewhere else (names as git prints
# them): while it reads; while the coordinator's session merges, commits and signs in a workspace
# (a merge driver, an editor, an ssh key command); and while it fetches or pushes (a credential
# helper, a rewritten URL that can become ext::<command>, a protocol allowance, an askpass
# program, another push URL or remote program), and hooks defined in config.
RUNS_PROGRAM_KEYS='^(filter\..*|diff\..*\.(textconv|command)|diff\.external|gpg\.program|gpg\..*\.program|gpg\.ssh\.defaultkeycommand|core\.sshcommand|merge\..*\.driver|core\.editor|sequence\.editor|core\.pager|credential\..*|url\..*\.(insteadof|pushinsteadof)|protocol\..*|core\.askpass|remote\..*\.(receivepack|uploadpack|pushurl)|hook\..*|core\.alternaterefscommand|http\..*|submodule\.recurse|(fetch|push)\.recursesubmodules)$'

repo_config_runs_nothing() {
  local dir=$1 found rc keys
  [ -d "$dir" ] && git "${SAFE_GIT_OPTS[@]}" -C "$dir" rev-parse --git-dir >/dev/null 2>&1 \
    || { echo "git could not read the repo's config in $dir, so its git commands are refused" >&2; return 1; }
  # Every scope, with the files each includes, and the scope of each entry: an included entry
  # counts as the scope of the file that includes it. Only local and worktree are the repo's own.
  found=$(git "${SAFE_GIT_OPTS[@]}" -C "$dir" config --show-scope --get-regexp "$RUNS_PROGRAM_KEYS" 2>/dev/null); rc=$?
  case "$rc" in
    0) ;;
    1) return 0 ;;   # nothing found
    *) echo "git could not read the repo's config in $dir, so its git commands are refused" >&2; return 1 ;;
  esac
  keys=$(printf '%s\n' "$found" | awk -F'\t' '$1 == "local" || $1 == "worktree" { split($2, w, " "); print w[1] }' | sort -u | paste -sd ' ' -)
  [ -z "$keys" ] && return 0
  echo "the repo's config in $dir names a program git could run, so its git commands are refused (G98): $keys" >&2
  return 1
}

safe_git() {
  if [ "${1-}" = -C ]; then
    repo_config_runs_nothing "${2-}" || return 1
  fi
  git "${SAFE_GIT_OPTS[@]}" "$@"
}
