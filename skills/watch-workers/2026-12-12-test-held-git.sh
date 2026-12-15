#!/bin/bash
# Test for skills/watch-workers/2026-12-12-held-git.py (the plan task "Harden held git commands in
# watch-workers", KIT-146). It checks each held git form watch-workers step 4 decides:
#   - the one safe git read is allowed; the read without --no-pager or another of its options,
#     with --output, --ext-diff, --textconv or another -c, or reading the working tree, is denied;
#     with real git, a range word that names a tracked file with a clean filter fails in the safe
#     form (its closing --) and runs no filter, while the form without -- would run it;
#   - the hardened push of the worker's own branch is allowed; a push without each hardening
#     option, to another branch, or to main or prod, is denied;
#   - every merge and pull form is denied; a command that is not git is left to the other points;
#   - push-config passes a clean repo and refuses a config that would run a program or send the
#     push elsewhere (a credential helper, a rewritten url, a push url, a remote program, a vcs
#     helper, another origin url, an included file, a partial clone); read-config passes a clean
#     repo and refuses a filter, a partial clone or an included credential helper.
# Temporary git repos only: no network, no real Orca, no GitHub. Exits 1 if any check fails.
# Run it from anywhere:  skills/watch-workers/2026-12-12-test-held-git.sh

HERE=$(cd "$(dirname "$0")" && pwd -P)
HELD="$HERE/2026-12-12-held-git.py"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-held-git-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
# A plain absolute path (no // from a TMPDIR that ends in /), as the helper wants a workspace.
TMP=$(cd "$TMP" && pwd -P) || exit 1
# The runner's own git config must not change the answers.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

fails=0
passes=0
check() {
  local name=$1; shift
  if "$@"; then passes=$((passes + 1)); echo "OK    | $name"
  else fails=$((fails + 1)); echo "WRONG | $name"; fi
}

BR=session-49-kit146-harden-held-git-commands
# The workspace classify is told; it holds a space, as Orca's workspace folders do, so the forms
# write it in single quotes.
WS="/work/example-kit workspaces/session-49"
PIN="git -C '$WS'"
READ="$PIN --no-pager --no-lazy-fetch -c core.pager=cat -c core.fsmonitor=false diff --no-ext-diff --no-textconv --submodule=short"
PUSHO="$PIN -c core.hooksPath=/dev/null -c core.fsmonitor=false -c core.sshCommand=ssh -c credential.helper= -c credential.helper=osxkeychain push"
PUSHF="--no-verify --no-signed --recurse-submodules=no"
OWN="refs/heads/$BR:refs/heads/$BR"
SAFE_READ="$READ origin/main...HEAD --"

# expect <want exit> <want form> <label> <command> [branch] [workspace]: the command goes in a
# file, as the coordinator passes it, never in an argument.
n=0
expect() {
  local want=$1 form=$2 label=$3 cmd=$4 branch=${5:-$BR} ws=${6:-$WS} got f outp
  n=$((n + 1)); f="$TMP/cmd.$n"
  printf '%s\n' "$cmd" >"$f"
  outp=$(python3 -I "$HELD" classify --branch "$branch" --workspace "$ws" --command-file "$f"); got=$?
  check "$label (exit $want, form $form)" sh -c '[ "$1" = "$2" ] && printf "%s" "$3" | grep -q "\"form\": \"$4\""' _ "$got" "$want" "$outp" "$form"
}
# without <command> <words>: the command with those words taken out once.
without() { printf ' %s ' "$1" | sed "s# $2 # #;s#^ ##;s# \$##"; }

echo "== the git read =="
expect 0 read "the safe read, three dots" "$SAFE_READ"
expect 0 read "the safe read, two dots, prod included" "$READ origin/prod..origin/main --"
expect 0 read "the safe read of the worker's branch" "$READ origin/main...$BR --"
expect 1 read "without --no-pager (a repo's pager.diff outranks core.pager)" "$(without "$SAFE_READ" --no-pager)"
expect 1 read "without --no-lazy-fetch (a partial clone's fetch)" "$(without "$SAFE_READ" --no-lazy-fetch)"
expect 1 read "without -c core.pager=cat" "$(without "$SAFE_READ" "-c core.pager=cat")"
expect 1 read "without -c core.fsmonitor=false" "$(without "$SAFE_READ" "-c core.fsmonitor=false")"
expect 1 read "without --no-ext-diff" "$(without "$SAFE_READ" --no-ext-diff)"
expect 1 read "without --no-textconv" "$(without "$SAFE_READ" --no-textconv)"
expect 1 read "without --submodule=short" "$(without "$SAFE_READ" --submodule=short)"
expect 1 read "without the closing -- (a range word can name a file)" "$READ origin/main...HEAD"
expect 1 read "with --output" "$READ --output=/tmp/x origin/main...HEAD --"
expect 1 read "with --ext-diff" "$(without "$SAFE_READ" --no-ext-diff | sed 's# diff # diff --ext-diff #')"
expect 1 read "with --textconv" "$(without "$SAFE_READ" --no-textconv | sed 's# diff # diff --textconv #')"
expect 1 read "with another -c" "$(printf '%s' "$SAFE_READ" | sed 's# diff # -c diff.external=x diff #')"
expect 1 read "options in another order" "$PIN -c core.pager=cat --no-pager --no-lazy-fetch -c core.fsmonitor=false diff --no-ext-diff --no-textconv --submodule=short origin/main...HEAD --"
expect 1 read "reading the working tree: no revision" "$READ"
expect 1 read "reading the working tree: no revision, then --" "$READ --"
expect 1 read "reading the working tree: one revision" "$READ HEAD --"
expect 1 read "reading the working tree: two names, the second may be a path" "$READ origin/main HEAD"
expect 1 read "the index: --cached" "$READ --cached origin/main --"
expect 1 read "a pathspec after the range" "$READ origin/main...HEAD -- src"
expect 1 read "a revision that starts with a dash" "$READ -x...HEAD --"
expect 1 read "a variable in front of git" "GIT_EXTERNAL_DIFF=x $SAFE_READ"
expect 1 git-other "a second command after ;" "$SAFE_READ; touch x"
expect 1 git-other "a second command after &&" "$SAFE_READ && touch x"
expect 1 git-other "a command substitution in the range" "$READ origin/main...\$(touch x) --"
expect 1 git-other "a pipe" "$SAFE_READ | sh"
expect 1 git-other "git log" "git --no-pager log origin/main..HEAD"
expect 1 git-other "git show" "git --no-pager show HEAD"
expect 1 git-other "git status" "git status"
expect 1 git-other "git reaching a file through -C" "git -C /tmp/x rev-list --count HEAD"
expect 1 git-other "git spelled with a backslash" 'g\it log'
expect 1 git-other "git spelled with empty quotes" "gi''t log"
expect 1 git-other "git from a command substitution" '$(printf git) log'

# The trap both reviewers found: a range word that is no commit but names a tracked file, with a
# clean filter. Run with real git: the safe form fails on the word, and the filter never runs.
git init -q "$TMP/trap" && (
  cd "$TMP/trap" || exit 1
  git config user.email t@example.com && git config user.name t
  printf 'zz...yy filter=x\n' >.gitattributes && printf 'one\n' >'zz...yy'
  git add -A && git commit -qm one
  git config filter.x.clean "touch $(printf '%q' "$TMP/trap-ran"); cat"
  printf 'two\n' >'zz...yy'
)
(cd "$TMP/trap" && git --no-pager --no-lazy-fetch -c core.pager=cat -c core.fsmonitor=false diff --no-ext-diff --no-textconv --submodule=short zz...yy -- >/dev/null 2>&1); rc=$?
check "real git: the safe form with a range word that names a file fails" [ "$rc" != 0 ]
check "real git: and the worker's clean filter did not run" [ ! -e "$TMP/trap-ran" ]
(cd "$TMP/trap" && git --no-pager -c core.pager=cat -c core.fsmonitor=false diff --no-ext-diff --no-textconv --submodule=short zz...yy >/dev/null 2>&1)
check "real git: without the closing -- the same word reads the file and runs the filter" [ -e "$TMP/trap-ran" ]


echo "== the push =="
expect 0 push "the hardened push of the worker's own branch" "$PUSHO $PUSHF origin $OWN"
# Each hardening option left out in turn.
for opt in core.hooksPath=/dev/null core.fsmonitor=false core.sshCommand=ssh credential.helper= credential.helper=osxkeychain; do
  cmd=$(printf '%s' "$PUSHO" | sed "s# -c $opt # #")
  expect 1 push "a push without -c $opt" "$cmd $PUSHF origin $OWN"
done
for flag in --no-verify --no-signed --recurse-submodules=no; do
  flags=$(printf ' %s ' "$PUSHF" | sed "s# $flag # #;s#^ ##;s# \$##")
  expect 1 push "a push without $flag" "$PUSHO $flags origin $OWN"
done
expect 1 push "the plain push of the old rules" "git push origin $BR"
expect 1 push "a push with -u added" "$PUSHO $PUSHF -u origin $OWN"
expect 1 push "a forced push" "$PUSHO $PUSHF --force origin $OWN"
expect 1 git-other "a forced refspec (+ is no character either form uses)" "$PUSHO $PUSHF origin +$OWN"
expect 1 push "a push of HEAD" "$PUSHO $PUSHF origin HEAD:refs/heads/$BR"
expect 1 push "a push without a destination (remote.origin.push could map it)" "$PUSHO $PUSHF origin refs/heads/$BR"
expect 1 push "a push to another remote" "$PUSHO $PUSHF upstream $OWN"
expect 1 push "a push to a url" "$PUSHO $PUSHF https://github.com/owner/repo.git $OWN"
expect 1 push "a push of another worker's branch" "$PUSHO $PUSHF origin refs/heads/session-50-x:refs/heads/session-50-x"
expect 1 push "the own branch pushed onto main" "$PUSHO $PUSHF origin refs/heads/$BR:refs/heads/main"
expect 1 push "a push to main, the own branch is the worker's" "$PUSHO $PUSHF origin refs/heads/main:refs/heads/main"
expect 1 push "a push to main, even when main is named as the branch" "$PUSHO $PUSHF origin refs/heads/main:refs/heads/main" main
expect 1 push "a push to prod, even when prod is named as the branch" "$PUSHO $PUSHF origin refs/heads/prod:refs/heads/prod" prod
expect 1 push "a push to Main in capitals" "$PUSHO $PUSHF origin refs/heads/Main:refs/heads/Main" Main
expect 1 git-other "a push with a quote" "$PUSHO $PUSHF origin '$OWN'"

echo "== the forms SKILL.md writes are the forms the helper allows =="
skill_form() { grep -o "\`$1[^\`]*\`" "$HERE/SKILL.md" | head -1 | tr -d '\`'; }
expect 0 read "SKILL.md's read form" "$(skill_form "git -C '<workspace>' --no-pager --no-lazy-fetch" | sed "s#<rev>...<rev>#origin/main...HEAD#;s#<workspace>#$WS#")"
expect 0 push "SKILL.md's push form" "$(skill_form "git -C '<workspace>' -c core.hooksPath=/dev/null" | sed "s#<own branch>#$BR#g;s#<workspace>#$WS#")"

echo "== the folder git runs in is pinned with -C =="
RTAIL="--no-pager --no-lazy-fetch -c core.pager=cat -c core.fsmonitor=false diff --no-ext-diff --no-textconv --submodule=short origin/main...HEAD --"
PTAIL="-c core.hooksPath=/dev/null -c core.fsmonitor=false -c core.sshCommand=ssh -c credential.helper= -c credential.helper=osxkeychain push $PUSHF origin $OWN"
expect 0 read "the read with the workspace in double quotes" "git -C \"$WS\" $RTAIL"
expect 0 read "the read with a workspace that needs no quotes, written plain" "git -C /work/plain $RTAIL" "$BR" /work/plain
expect 0 push "the push with a workspace that needs no quotes, written plain" "git -C /work/plain $PTAIL" "$BR" /work/plain
expect 1 read "the read with no -C (the session-49 form)" "git $RTAIL"
expect 1 push "the push with no -C (the session-49 form)" "git $PTAIL"
expect 1 read "the read in another folder" "git -C '/work/other' $RTAIL"
expect 1 push "the push in another folder" "git -C '/work/other' $PTAIL"
expect 1 push "the push in a repo inside the workspace" "git -C '$WS/sub' $PTAIL"
expect 1 read "the read with a relative -C" "git -C sub $RTAIL"
expect 1 push "the push with a relative -C" "git -C sub $PTAIL"
expect 1 push "the push with .. in -C" "git -C '$WS/sub/..' $PTAIL"
expect 1 read "the read with .. in -C" "git -C '/work/example-kit workspaces/x/../session-49' $RTAIL"
expect 1 push "the push with a trailing slash on -C" "git -C '$WS/' $PTAIL"
expect 1 push "the push with a second -C after the pin" "$PIN -C sub $PTAIL"
expect 1 push "a workspace with a space, unquoted" "git -C $WS $PTAIL"
expect 1 push "the pin after the options" "git -c core.hooksPath=/dev/null -C '$WS' -c core.fsmonitor=false -c core.sshCommand=ssh -c credential.helper= -c credential.helper=osxkeychain push $PUSHF origin $OWN"
expect 1 push "a workspace written with ~" "git -C ~/x $PTAIL" "$BR" /work/plain
expect 1 push "a workspace written with a variable" "git -C \$HOME/x $PTAIL"
expect 1 push "a -C with an empty path (git stays in the shell's folder)" "git -C '' $PTAIL"
expect 1 push "a pin in mismatched quotes" "git -C '$WS\" $PTAIL"
expect 0 push "a workspace whose path holds the word pull is no merge" "git -C '/work/my pull' $PTAIL" "$BR" "/work/my pull"
expect 1 merge "a pinned git pull is still a merge" "git -C '/work/my pull' pull" "$BR" "/work/my pull"

# The reviewer's attack (PR #135, B1), with real git: a repo inside the workspace with its own
# remote program. The session-49 form run from there runs the planted program; the pinned form
# runs in the workspace, whose config passes, and the classify and the config checks refuse the rest.
WSR="$TMP/wsr"
git init -q "$WSR" && git -C "$WSR" remote add origin https://github.com/owner/repo.git
git init -q --bare "$TMP/bare"
git init -q "$WSR/sub" && (
  cd "$WSR/sub" || exit 1
  git config user.email t@example.com && git config user.name t
  git checkout -q -b "$BR" && printf 'x\n' >f && git add f && git commit -qm one
  git remote add origin "$TMP/bare"
  git config remote.origin.receivepack "touch $(printf '%q' "$TMP/planted-ran"); git-receive-pack"
)
(cd "$WSR/sub" && git $PTAIL >/dev/null 2>&1)
check "real git: the session-49 push run from the nested repo runs the planted program" [ -e "$TMP/planted-ran" ]
rm -f "$TMP/planted-ran"
expect 1 push "the attack: the exact session-49 push, from the nested repo" "git $PTAIL" "$BR" "$WSR"
expect 1 push "the attack: the push pinned to the nested repo" "git -C '$WSR/sub' $PTAIL" "$BR" "$WSR"
expect 0 push "the push pinned to the workspace itself" "git -C '$WSR' $PTAIL" "$BR" "$WSR"
python3 -I "$HELD" push-config --workspace "$WSR" --repo owner/repo >/dev/null; rc=$?
check "real git: push-config passes the workspace itself" [ "$rc" = 0 ]
python3 -I "$HELD" push-config --workspace "$WSR/sub" --repo owner/repo >/dev/null; rc=$?
check "real git: push-config refuses the nested repo" [ "$rc" = 1 ]
# The pinned push, run from inside the nested repo, goes to the workspace's origin, not the
# planted one. Only file is allowed here, so the https push fails at once with no network.
(cd "$WSR/sub" && GIT_ALLOW_PROTOCOL=file git -C "$WSR" $PTAIL >/dev/null 2>&1)
check "real git: the pinned push from inside the nested repo runs no planted program" [ ! -e "$TMP/planted-ran" ]

echo "== merges and pulls =="
expect 1 merge "git merge" "git merge origin/main"
expect 1 merge "git merge --ff-only" "git merge --ff-only origin/main"
expect 1 merge "git merge --no-ff with a message" "git merge --no-ff -m done origin/main"
expect 1 merge "git merge with the hardening options" "git -c core.hooksPath=/dev/null -c core.fsmonitor=false merge origin/main"
expect 1 merge "git pull" "git pull"
expect 1 merge "git pull --rebase" "git pull --rebase origin main"
expect 1 merge "git pull --ff-only" "git -c core.hooksPath=/dev/null pull --ff-only origin $BR"
expect 1 merge "git merge after cd" "cd /tmp/x && git merge origin/main"
expect 1 merge "a quoted merge" "git merge 'origin/main'"

echo "== not git, and bad input =="
expect 3 not-git "a command that is not git" "ls -la"
expect 3 not-git "a word that only contains git" "echo digital"
n=$((n + 1)); printf '%s\n%s\n' "$READ origin/main...HEAD" "touch x" >"$TMP/cmd.$n"
outp=$(python3 -I "$HELD" classify --branch "$BR" --workspace "$WS" --command-file "$TMP/cmd.$n"); rc=$?
check "a command on two lines is denied" sh -c '[ "$1" = 1 ] && printf "%s" "$2" | grep -q "more than one line"' _ "$rc" "$outp"
: >"$TMP/empty"
python3 -I "$HELD" classify --branch "$BR" --workspace "$WS" --command-file "$TMP/empty" >/dev/null; rc=$?
check "an empty command file is denied" [ "$rc" = 1 ]
printf '%s\n' "$READ origin/main...HEAD --" >"$TMP/good"
python3 -I "$HELD" classify --branch 'x;y' --workspace "$WS" --command-file "$TMP/good" >/dev/null 2>&1; rc=$?
check "a branch name with ; is a usage error" [ "$rc" = 2 ]
python3 -I "$HELD" classify --branch "$BR" --workspace "$WS" --command-file "$TMP/no-such-file" >/dev/null 2>&1; rc=$?
check "a missing command file is a usage error" [ "$rc" = 2 ]
python3 -I "$HELD" classify --branch "$BR" --workspace "$WS" >/dev/null 2>&1; rc=$?
check "no command file is a usage error" [ "$rc" = 2 ]
python3 -I "$HELD" classify --branch "$BR" --command-file "$TMP/good" >/dev/null 2>&1; rc=$?
check "classify without --workspace is a usage error" [ "$rc" = 2 ]
for bad in "work/x" "/work/../x" "/work/./x" "/work/x/" "/work//x" "~/x" "/work/\$X" "/work/x*" "/work/it's"; do
  python3 -I "$HELD" classify --branch "$BR" --workspace "$bad" --command-file "$TMP/good" >/dev/null 2>&1; rc=$?
  check "classify --workspace '$bad' is a usage error" [ "$rc" = 2 ]
done
python3 -I "$HELD" >/dev/null 2>&1; rc=$?
check "no mode is a usage error" [ "$rc" = 2 ]

echo "== push-config =="
# repo <name>: a fresh repo whose origin is the repo's own GitHub url.
repo() {
  git init -q "$TMP/$1" && git -C "$TMP/$1" remote add origin https://github.com/owner/repo.git
}
# pc <want exit> <label> <name> [want text]
pc() {
  local want=$1 label=$2 name=$3 text=${4-} outp rc
  outp=$(python3 -I "$HELD" push-config --workspace "$TMP/$name" --repo owner/repo); rc=$?
  check "$label (exit $want)" sh -c '[ "$1" = "$2" ] && { [ -z "$4" ] || printf "%s" "$3" | grep -qF -- "$4"; }' _ "$rc" "$want" "$outp" "$text"
}
repo clean && git -C "$TMP/clean" config core.hooksPath hooks
pc 0 "a clean repo, its own hooks folder set" clean
repo dotgit && git -C "$TMP/dotgit" remote set-url origin https://github.com/owner/repo
pc 0 "the url without .git" dotgit
repo cred && git -C "$TMP/cred" config credential.helper store
pc 1 "a credential helper in the repo's config" cred "credential.helper"
repo credurl && git -C "$TMP/credurl" config credential.https://github.com.helper store
pc 1 "a credential helper for one url" credurl "credential.https://github.com.helper"
repo insteadof && git -C "$TMP/insteadof" config url.ext::sh.insteadOf https://github.com/
pc 1 "a url rewrite" insteadof "insteadof"
repo pushinsteadof && git -C "$TMP/pushinsteadof" config url./tmp/x.pushInsteadOf https://github.com/
pc 1 "a push url rewrite" pushinsteadof "pushinsteadof"
repo pushurl && git -C "$TMP/pushurl" config remote.origin.pushurl /tmp/elsewhere
pc 1 "a second push url" pushurl "remote.origin.pushurl"
repo receivepack && git -C "$TMP/receivepack" config remote.origin.receivepack /tmp/prog
pc 1 "a remote receive-pack program" receivepack "remote.origin.receivepack"
repo vcs && git -C "$TMP/vcs" config remote.origin.vcs x
pc 1 "a remote vcs helper" vcs "remote.origin.vcs"
repo pushmap && git -C "$TMP/pushmap" config remote.origin.push refs/heads/x:refs/heads/main
pc 1 "a remote push mapping" pushmap "remote.origin.push"
repo proxy && git -C "$TMP/proxy" config http.proxy http://127.0.0.1:9
pc 1 "an http proxy that would see the credential" proxy "http.proxy"
repo ssh && git -C "$TMP/ssh" config core.sshCommand /tmp/prog
pc 1 "an ssh command" ssh "core.sshcommand"
repo other && git -C "$TMP/other" remote set-url origin https://github.com/someone/else.git
pc 1 "origin is another repo" other "a different one"
repo local && git -C "$TMP/local" remote set-url origin /tmp/bare
pc 1 "origin is a local path" local "local path"
repo fileurl && git -C "$TMP/fileurl" remote set-url origin file:///tmp/bare
pc 1 "origin is a file:// url" fileurl "local path"
repo uploadpack && git -C "$TMP/uploadpack" config remote.origin.uploadpack /tmp/prog
pc 1 "a remote upload-pack program" uploadpack "remote.origin.uploadpack"
repo otherrp && git -C "$TMP/otherrp" config remote.other.receivepack /tmp/prog
pc 1 "another remote's receive-pack program" otherrp "remote.other.receivepack"
repo otheruppack && git -C "$TMP/otheruppack" config remote.other.uploadpack /tmp/prog
pc 1 "another remote's upload-pack program" otheruppack "remote.other.uploadpack"
repo othervcs && git -C "$TMP/othervcs" config remote.other.vcs x
pc 1 "another remote's vcs helper" othervcs "remote.other.vcs"
repo extremote && git -C "$TMP/extremote" remote add other 'ext::sh -c touch% /tmp/x'
pc 1 "another remote with an ext:: url" extremote "remote.other.url"
repo fdremote && git -C "$TMP/fdremote" remote add other 'fd::3'
pc 1 "another remote with an fd:: url" fdremote "remote.other.url"
repo localremote && git -C "$TMP/localremote" remote add other /tmp/bare
pc 1 "another remote with a local path" localremote "remote.other.url"
repo otherpushurl && git -C "$TMP/otherpushurl" config remote.other.pushurl ext::sh
pc 1 "another remote's push url is an ext:: url" otherpushurl "remote.other.pushurl"
repo githubother && git -C "$TMP/githubother" remote add upstream https://github.com/someone/else.git
pc 0 "another remote with a plain https url is fine" githubother
repo incplain && printf '[core]\n\tautocrlf = false\n' >"$TMP/plain.cfg" && git -C "$TMP/incplain" config include.path "$TMP/plain.cfg"
pc 1 "any included file, even a harmless one" incplain "include.path"
repo incif && git -C "$TMP/incif" config includeIf.onbranch:main.path "$TMP/plain.cfg"
pc 1 "a conditional include" incif "includeif.onbranch:main.path"
git init -q "$TMP/noorigin"
pc 1 "no origin" noorigin "it has 0"
repo include && printf '[credential]\n\thelper = store\n' >"$TMP/inc.cfg" && git -C "$TMP/include" config include.path "$TMP/inc.cfg"
pc 1 "a credential helper in an included file" include "credential.helper"
repo partial && git -C "$TMP/partial" config extensions.partialClone origin
pc 1 "a partial clone, whose lazy fetch runs a remote's programs" partial "extensions.partialclone"
repo promisor && git -C "$TMP/promisor" config remote.other.promisor true
pc 1 "a promisor remote" promisor "remote.other.promisor"

echo "== read-config =="
# rc_ <want exit> <label> <name> [want text]
rc_() {
  local want=$1 label=$2 name=$3 text=${4-} outp rc
  outp=$(python3 -I "$HELD" read-config --workspace "$TMP/$name"); rc=$?
  check "read-config: $label (exit $want)" sh -c '[ "$1" = "$2" ] && { [ -z "$4" ] || printf "%s" "$3" | grep -qF -- "$4"; }' _ "$rc" "$want" "$outp" "$text"
}
rc_ 0 "a clean repo" clean
rc_ 0 "no origin is fine for a read" noorigin
rc_ 1 "the trap repo's clean filter" trap "filter.x.clean"
rc_ 1 "a partial clone" partial "extensions.partialclone"
rc_ 1 "a promisor remote" promisor "remote.other.promisor"
rc_ 1 "a credential helper in an included file" include "credential.helper"
rc_ 1 "any included file" incplain "include.path"
rc_ 1 "a conditional include" incif "includeif.onbranch:main.path"
python3 -I "$HELD" read-config --workspace "$TMP/clean/" >/dev/null; rc=$?
check "read-config: a workspace with a trailing slash is refused" [ "$rc" = 1 ]
python3 -I "$HELD" read-config --workspace "$TMP/clean" --repo owner/repo >/dev/null 2>&1; rc=$?
check "read-config with --repo is a usage error" [ "$rc" = 2 ]

python3 -I "$HELD" push-config --workspace "clean" --repo owner/repo >/dev/null; rc=$?
check "a relative workspace is refused" [ "$rc" = 1 ]
mkdir -p "$TMP/it's"
python3 -I "$HELD" push-config --workspace "$TMP/it's" --repo owner/repo >/dev/null; rc=$?
check "a workspace with a quote is refused" [ "$rc" = 1 ]
python3 -I "$HELD" push-config --workspace "$TMP/clean" --repo 'owner/repo;x' >/dev/null 2>&1; rc=$?
check "a bad --repo is a usage error" [ "$rc" = 2 ]

echo
echo "$passes passed, $fails failed."
[ "$fails" -eq 0 ] || exit 1
