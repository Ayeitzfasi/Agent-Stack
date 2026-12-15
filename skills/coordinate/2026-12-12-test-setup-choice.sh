#!/usr/bin/env bash
# Tests skills/coordinate/2026-12-12-setup-choice.py, the round's --setup run / --setup skip
# choice (KIT-167), on made-up repos in a temporary folder. No network, no Orca, no GitHub.
#
#   bash skills/coordinate/2026-12-12-test-setup-choice.sh
#
# Exit 0 when every case is right.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd -P)"
helper="$here/2026-12-12-setup-choice.py"
tpl="$here/../../templates/project"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/test-setup-choice.XXXXXX")" || exit 1
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
approved="$tmp/approved.json"

ok=0; bad=0
# expect <name> <run|skip> <text the reason must hold, or empty> -- <helper args>
expect() {
  local name="$1" want="$2" text="$3" out got
  shift 4
  out="$(python3 -I "$helper" decide --approved "$approved" "$@" 2>&1)"
  got="$(printf '%s' "$out" | python3 -I -c 'import json,sys; print(json.loads(sys.stdin.read())["setup"])' 2>/dev/null)"
  if [ "$got" = "$want" ] && { [ -z "$text" ] || printf '%s' "$out" | grep -qF -- "$text"; }; then
    echo "OK: $name -> $got"; ok=$((ok + 1))
  else
    echo "FAIL: $name -> wanted $want${text:+ with '$text'}, got: $out"; bad=$((bad + 1))
  fi
}

# A made-up repo: main holds the given orca.yaml and the template's scripts; origin/main points at it.
make_repo() {
  local dir="$tmp/$1" yaml="$2"
  mkdir -p "$dir/scripts/seed"
  git -C "$dir" init -q -b main
  cp "$tpl/scripts/setup.sh" "$dir/scripts/setup.sh"
  printf '#!/usr/bin/env bash\necho checks\n' > "$dir/scripts/check.sh"
  printf '{}\n' > "$dir/scripts/seed/2026-12-12-sample-data.json"
  printf 'readme\n' > "$dir/README.md"
  [ -n "$yaml" ] && cp "$yaml" "$dir/orca.yaml"
  git -C "$dir" add -A && git -C "$dir" commit -qm base
  git -C "$dir" update-ref refs/remotes/origin/main HEAD
}
# change <repo> <branch> <file> [remote]: a commit on a branch from main that changes one file.
change() {
  local dir="$tmp/$1"
  git -C "$dir" checkout -q -B "$2" main
  printf 'changed\n' >> "$dir/$3"
  git -C "$dir" add -A && git -C "$dir" commit -qm "change $3"
  if [ "${4-}" = remote ]; then
    git -C "$dir" update-ref "refs/remotes/origin/$2" HEAD
    git -C "$dir" reset -q --hard main
  fi
  git -C "$dir" checkout -q main
}

echo "== The starter template's orca.yaml"
make_repo t "$tpl/orca.yaml"
expect "template orca.yaml, branch not made yet -> run" run "starter template" -- --repo "$tmp/t" --branch session-01-x-new
git -C "$tmp/t" branch -q session-02-x-same main
expect "template orca.yaml, branch same as main -> run" run "" -- --repo "$tmp/t" --branch session-02-x-same
change t session-03-x-readme README.md
expect "branch changed only README.md -> run" run "" -- --repo "$tmp/t" --branch session-03-x-readme
change t session-04-x-yaml orca.yaml
expect "branch changed orca.yaml -> skip" skip "changes orca.yaml" -- --repo "$tmp/t" --branch session-04-x-yaml
change t session-05-x-setup scripts/setup.sh
expect "branch changed scripts/setup.sh -> skip" skip "scripts/setup.sh" -- --repo "$tmp/t" --branch session-05-x-setup
change t session-06-x-check scripts/check.sh
expect "branch changed scripts/check.sh, which setup.sh names -> skip" skip "scripts/check.sh" -- --repo "$tmp/t" --branch session-06-x-check
change t session-07-x-pushed scripts/setup.sh remote
expect "only origin's copy of the branch changed setup.sh -> skip" skip "refs/remotes/origin/session-07-x-pushed" -- --repo "$tmp/t" --branch session-07-x-pushed
expect "base ref missing -> skip" skip "cannot read" -- --repo "$tmp/t" --branch session-01-x-new --base origin/nothing

echo "== No orca.yaml"
make_repo n ""
expect "no orca.yaml -> skip" skip "has no orca.yaml" -- --repo "$tmp/n" --branch session-01-x-new

echo "== An adopted repo's own orca.yaml"
printf 'scripts:\n  setup: bash scripts/setup.sh\n  archive: echo bye\n' > "$tmp/adopted.yaml"
make_repo a "$tmp/adopted.yaml"
expect "adopted orca.yaml with no passed check -> skip" skip "no passed adopt check" -- --repo "$tmp/a" --branch session-01-x-new
fp="$(python3 -I "$helper" fingerprint --repo "$tmp/a")"
printf '{"0000": "another repo", "%s": "made-up repo a, checked in this test"}\n' "$fp" > "$approved"
expect "adopted orca.yaml that passed the check -> run" run "passed the adopt check" -- --repo "$tmp/a" --branch session-01-x-new
change a session-02-x-setup scripts/setup.sh
expect "adopted, passed, branch changed setup.sh -> skip" skip "scripts/setup.sh" -- --repo "$tmp/a" --branch session-02-x-setup
printf 'more\n' >> "$tmp/a/scripts/check.sh"
git -C "$tmp/a" commit -qam "main changes check.sh"; git -C "$tmp/a" update-ref refs/remotes/origin/main HEAD
expect "adopted, main changed a named script since the check -> skip" skip "no passed adopt check" -- --repo "$tmp/a" --branch session-01-x-new
printf 'not json' > "$approved"
expect "approved file unreadable -> skip" skip "could not decide" -- --repo "$tmp/a" --branch session-01-x-new
expect "template repo is not hurt by a bad approved file -> run" run "" -- --repo "$tmp/t" --branch session-01-x-new
rm -f "$approved"

echo "== Arguments"
if python3 -I "$helper" decide --repo "$tmp/t" --branch 'x;y' >/dev/null 2>&1; then
  echo "FAIL: a branch with a ; was accepted"; bad=$((bad + 1))
else
  rc=$?; if [ "$rc" -eq 2 ]; then echo "OK: a branch with a ; -> exit 2"; ok=$((ok + 1)); else echo "FAIL: a branch with a ; -> exit $rc"; bad=$((bad + 1)); fi
fi
if python3 -I "$helper" fingerprint --repo "$tmp/n" >/dev/null 2>&1; then
  echo "FAIL: fingerprint of a repo with no orca.yaml succeeded"; bad=$((bad + 1))
else
  echo "OK: fingerprint of a repo with no orca.yaml fails"; ok=$((ok + 1))
fi

echo "setup-choice: $ok OK, $bad failed"
[ "$bad" -eq 0 ]
