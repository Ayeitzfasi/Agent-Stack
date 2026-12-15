#!/bin/bash
# Tests the kit version check (2026-12-13-kit-version.py) and the precheck's "kit behind" reason
# (2026-12-06-precheck.sh; session 167, KITVER). It never reaches GitHub: a stand-in gh on PATH
# answers the one call, and a stand-in plugin folder named after a commit holds copies of the two
# scripts beside a stand-in round-state.py. Everything it writes is under a temp folder it makes
# and removes.
#
#   bash skills/coordinate/2026-12-13-test-kit-version.sh
HERE=$(cd "$(dirname "$0")" && pwd -P)
KV_SRC="$HERE/2026-12-13-kit-version.py"
PRE_SRC="$HERE/2026-12-06-precheck.sh"
PY=$(command -v python3) || { echo "python3 not found"; exit 1; }
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
pass=0
fail=0
check() {  # check <name> <command...>: passes when the command succeeds
  local name=$1; shift
  if "$@"; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL: $name"; fi
}
is() { [ "$1" = "$2" ]; }
has() { grep -qF -- "$2" "$1"; }
hasnt() { ! grep -qF -- "$2" "$1"; }

INSTALLED=abcdef012345
HEAD_CURRENT=abcdef0123456789abcdef0123456789abcdef01
HEAD_BEHIND=0123456789abcdef0123456789abcdef01234567
HEAD_NEWER=fedcba9876543210fedcba9876543210fedcba98
S="$T/stub"
mkdir -p "$S" "$T/bin"
export KV_STUB="$S"

# The stand-in gh: logs every call, fails like a network error when $S/gh-fail exists, and
# otherwise prints $S/head (what --jq .sha would give).
cat > "$T/bin/gh" <<'__GH__'
#!/bin/bash
S="${KV_STUB:?}"
echo "gh $*" >> "$S/gh.log"
[ -f "$S/gh-fail" ] && { echo "error connecting to api.github.com" >&2; exit 1; }
if [ -d "$S/repo" ]; then
  case "$2" in
    repos/Example/kit/git/ref/heads/*) git -C "$S/repo" rev-parse --verify "refs/heads/${2##*/}" ;;
    *) echo "expected an explicit heads ref" >&2; exit 1 ;;
  esac
  exit $?
fi
cat "$S/head"
__GH__
# A stand-in claude: the check must never run the update, so any call is logged and caught.
cat > "$T/bin/claude" <<'__CL__'
#!/bin/bash
echo "claude $*" >> "${KV_STUB:?}/claude.log"
__CL__
chmod +x "$T/bin/gh" "$T/bin/claude"
export PATH="$T/bin:$PATH"

# The stand-in installed plugin: a folder named after a commit's first 12 characters.
P="$T/plugins/cache/zeroe/zeroe-agentic/$INSTALLED"
mkdir -p "$P/skills/coordinate"
cp "$KV_SRC" "$PRE_SRC" "$P/skills/coordinate/"
KV="$P/skills/coordinate/2026-12-13-kit-version.py"
PRE="$P/skills/coordinate/2026-12-06-precheck.sh"
# A repo checkout: its folder is not named after a commit.
C="$T/checkout"
mkdir -p "$C/skills/coordinate"
cp "$KV_SRC" "$C/skills/coordinate/"
KVC="$C/skills/coordinate/2026-12-13-kit-version.py"

run_kv() {  # run_kv <script> <args...>: stdout to $T/out, stderr to $T/err, exit code in $rc
  : > "$S/gh.log"
  "$PY" -I "$@" > "$T/out" 2> "$T/err"; rc=$?
}

# ---------------------------------------------------------------- installed
run_kv "$KV" installed
check "installed: exit 0 from a plugin folder named after a commit" is "$rc" 0
check "installed: prints the folder's 12 characters" is "$(cat "$T/out")" "$INSTALLED"
run_kv "$KVC" installed
check "installed: exit 2 when the folder is not a commit" is "$rc" 2
check "installed: says the folder is not named after a commit" has "$T/err" "not named after a commit"
check "installed: prints nothing on stdout then" is "$(cat "$T/out")" ""

# ---------------------------------------------------------------- source
printf '%s\n' "$HEAD_BEHIND" > "$S/head"
run_kv "$KV" source --repo Example/kit
check "source: exit 0" is "$rc" 0
check "source: prints the head commit" is "$(cat "$T/out")" "$HEAD_BEHIND"
check "source: one gh call, for main by default" is "$(cat "$S/gh.log")" "gh api repos/Example/kit/git/ref/heads/main --jq .object.sha"
run_kv "$KV" source --repo Example/kit --branch prod
check "source: --branch prod asks for prod" is "$(cat "$S/gh.log")" "gh api repos/Example/kit/git/ref/heads/prod --jq .object.sha"
# GitHub stand-in backed by real refs. A tag alone is never a release branch.
git init -qb main "$S/repo" || exit 1
commit_ref() { git -C "$S/repo" -c user.email=test@example.invalid -c user.name=Test commit -q --allow-empty -m "$1"; }
commit_ref first || exit 1
first=$(git -C "$S/repo" rev-parse HEAD)
run_kv "$KV" source --repo Example/kit
check "main-only install selects main" is "$(cat "$T/out")" "$first"
git -C "$S/repo" tag prod "$first" || exit 1
run_kv "$KV" source --repo Example/kit --branch prod
check "a prod tag alone is not a release" is "$rc" 3
commit_ref released || exit 1
released=$(git -C "$S/repo" rev-parse HEAD)
git -C "$S/repo" branch prod "$released" || exit 1
commit_ref unreleased || exit 1
run_kv "$KV" source --repo Example/kit --branch prod
check "prod branch wins over its older tag and unreleased main" is "$(cat "$T/out")" "$released"
run_kv "$KV" source --repo Example/kit --branch main
check "an explicit main stays on main" is "$(cat "$T/out")" "$(git -C "$S/repo" rev-parse HEAD)"
mv "$S/repo" "$T/refs-tested"
touch "$S/gh-fail"
run_kv "$KV" source --repo Example/kit
check "source: exit 3 when gh fails" is "$rc" 3
check "source: says gh failed" has "$T/err" "gh failed"
rm -f "$S/gh-fail"
printf 'Not Found\n' > "$S/head"
run_kv "$KV" source --repo Example/kit
check "source: exit 3 when gh gives no commit" is "$rc" 3
run_kv "$KV" source --repo 'not a repo'
check "source: exit 3 for a repo that is not owner/name" is "$rc" 3
check "source: no gh call for a bad repo" is "$(cat "$S/gh.log")" ""
run_kv "$KV" source --repo Example/kit --branch=--paginate
check "source: exit 3 for a branch that starts with a dash" is "$rc" 3
check "source: no gh call for a bad branch" is "$(cat "$S/gh.log")" ""
printf '%s\n' "$HEAD_BEHIND" > "$S/head"
PATH="$T/nogh" "$PY" -I "$KV" source --repo Example/kit > "$T/out" 2> "$T/err"; rc=$?
check "source: exit 3 when gh is not installed" is "$rc" 3
check "source: says gh is not installed" has "$T/err" "gh is not installed"

# ---------------------------------------------------------------- check
printf '%s\n' "$HEAD_CURRENT" > "$S/head"
run_kv "$KV" check --repo Example/kit
check "check current: exit 0" is "$rc" 0
check "check current: says so" is "$(cat "$T/out")" "kit current at $INSTALLED"
printf '%s\n' "$HEAD_BEHIND" > "$S/head"
run_kv "$KV" check --repo Example/kit
check "check behind: exit 4" is "$rc" 4
check "check behind: names both commits and the branch" is "$(cat "$T/out")" "kit behind: installed $INSTALLED, main at ${HEAD_BEHIND:0:12}"
run_kv "$KV" check --repo Example/kit --branch prod
check "check behind: names the branch it was given" is "$(cat "$T/out")" "kit behind: installed $INSTALLED, prod at ${HEAD_BEHIND:0:12}"
check "check: one gh call" is "$(wc -l < "$S/gh.log" | tr -d ' ')" 1
check "check: never runs the update" is "$(cat "$S/claude.log" 2>/dev/null)" ""
run_kv "$KVC" check --repo Example/kit
check "check: exit 3 when the folder is not a commit" is "$rc" 3
check "check: says the installed kit cannot be read" has "$T/err" "the installed kit cannot be read"
touch "$S/gh-fail"
run_kv "$KV" check --repo Example/kit
check "check: exit 3 when gh fails" is "$rc" 3
check "check: says the install source cannot be read" has "$T/err" "the install source cannot be read"
check "check: no current or behind line when gh fails" is "$(cat "$T/out")" ""
rm -f "$S/gh-fail"

# ---------------------------------------------------------------- the precheck's reason
# A stand-in round-state.py beside the precheck copy: precheck exits with $S/precheck-rc (printing
# a reason on 0), is-kit exits 0 unless $S/not-kit exists, get <run> repo prints Example/kit.
cat > "$P/skills/coordinate/2026-12-06-round-state.py" <<'__RS__'
import os, sys
S = os.environ["KV_STUB"]
cmd = sys.argv[1]
with open(os.path.join(S, "rs.log"), "a") as f:
    f.write(" ".join(sys.argv[1:]) + "\n")
if cmd == "precheck":
    rc = int(open(os.path.join(S, "precheck-rc")).read().strip())
    if rc == 0:
        print("4 new message(s)")
    sys.exit(rc)
if cmd == "is-kit":
    sys.exit(3 if os.path.exists(os.path.join(S, "not-kit")) else 0)
if cmd == "get" and sys.argv[3:] == ["repo"]:
    print("Example/kit")
    sys.exit(0)
sys.exit(1)
__RS__
Z="$T/zeroe"
RUN=run-kv
mkdir -p "$Z/coordinator/$RUN"
MARK="$Z/coordinator/$RUN/kit-version-precheck.json"
pre() {  # pre: run the precheck copy; stdout to $T/pout, stderr to $T/perr, exit code in $rc
  : > "$S/gh.log"
  env -u CLAUDE_PLUGIN_ROOT ZEROE_AGENTIC_DIR="$Z" bash "$PRE" "$RUN" > "$T/pout" 2> "$T/perr"; rc=$?
}
echo 1 > "$S/precheck-rc"

printf '%s\n' "$HEAD_BEHIND" > "$S/head"
pre
check "precheck behind: exit 0" is "$rc" 0
check "precheck behind: gives the reason line" is "$(cat "$T/pout")" "kit behind its install source: kit behind: installed $INSTALLED, main at ${HEAD_BEHIND:0:12}"
check "precheck behind: asks the source branch main" has "$S/gh.log" "git/ref/heads/main"
check "precheck behind: keeps the head it reported" has "$MARK" "\"reported_head\": \"${HEAD_BEHIND:0:12}\""
pre
check "precheck behind again, same head: exit 1" is "$rc" 1
check "precheck behind again, same head: no reason" is "$(cat "$T/pout")" ""
printf '%s\n' "$HEAD_NEWER" > "$S/head"
pre
check "precheck behind, new head: exit 0" is "$rc" 0
check "precheck behind, new head: reports it" has "$T/pout" "main at ${HEAD_NEWER:0:12}"
printf '%s\n' "$HEAD_CURRENT" > "$S/head"
pre
check "precheck current: exit 1" is "$rc" 1
check "precheck current: no reason" is "$(cat "$T/pout")" ""
check "precheck: never runs the update" is "$(cat "$S/claude.log" 2>/dev/null)" ""

touch "$S/gh-fail"
pre
check "precheck, gh failing: exit 1" is "$rc" 1
check "precheck, gh failing: no reason" is "$(cat "$T/pout")" ""
check "precheck, gh failing: a line on stderr" has "$T/perr" "precheck: the kit version was not checked"
rm -f "$S/gh-fail"

printf '%s\n' "$HEAD_BEHIND" > "$S/head"
touch "$S/not-kit"
pre
check "precheck, not the kit's repo: exit 1" is "$rc" 1
check "precheck, not the kit's repo: no source call" is "$(cat "$S/gh.log")" ""
rm -f "$S/not-kit"

echo 3 > "$S/precheck-rc"
pre
check "precheck, lock held: exit 1" is "$rc" 1
check "precheck, lock held: no source call" is "$(cat "$S/gh.log")" ""

echo 0 > "$S/precheck-rc"
pre
check "precheck, other reasons too: exit 0" is "$rc" 0
check "precheck, other reasons too: keeps the helper's reason" has "$T/pout" "4 new message(s)"
check "precheck, other reasons too: adds the kit reason" has "$T/pout" "kit behind its install source: kit behind: installed $INSTALLED, main at ${HEAD_BEHIND:0:12}"
check "precheck: the mark is the only file in the state folder" is "$(cd "$Z/coordinator/$RUN" && find . -type f)" "./kit-version-precheck.json"

# KIT-592: a round cannot see the precheck's reasons, so the coordinate skill's step i asks the
# check itself and raises one needs-you item per source head; the coordinator's session updates
# the kit and closes it.
SKILL_MD="$HERE/SKILL.md"
CSESS_MD="$HERE/2026-12-12-coordinator-session.md"
check "round: step i asks the check itself, written out in full" has "$SKILL_MD" "python3 -I <plugin root>/skills/coordinate/2026-12-13-kit-version.py check --repo <owner/name>"
check "round: step i names the item's id form, one per source head" has "$SKILL_MD" "owner-step:<owner/name>:kit-behind-<head12>"
check "round: only in the kit's own run" has "$SKILL_MD" "only when step a's \`is-kit\` exited 0"
check "round: never runs the update itself" has "$SKILL_MD" "A round never runs \`claude plugin\` and never updates the kit"
check "session: the kit update's trigger is the round's item" has "$CSESS_MD" "The trigger is the needs-you item \`owner-step:<owner/name>:kit-behind-<head12>\`"
check "session: closes the item once the kit is current" has "$CSESS_MD" "the session closes every open \`kit-behind-\` item with \`python3 -I <plugin root>/skills/needs-you/2026-12-06-needs-you.py done --id <id>\`"
check "session: the old 'ask check again at the first round' sentence is gone" hasnt "$CSESS_MD" "again at the first round with none"

echo
echo "kit-version: $pass passed, $fail wrong"
[ "$fail" -eq 0 ]
