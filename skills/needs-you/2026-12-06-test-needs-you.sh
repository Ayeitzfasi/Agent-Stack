#!/bin/bash
# Test for the needs-you script. Prints one line per check:  OK|WRONG | check
# Exits 1 if any check is wrong. Run it from anywhere:
#   skills/needs-you/2026-12-06-test-needs-you.sh
#
# Everything happens in one mktemp folder, deleted at the end: a made-up ZEROE_AGENTIC_DIR,
# a made-up coordinator queue, a made-up Ledger open-items file, and a stand-in 'gh' first on
# PATH that answers from canned pull requests and logs what it was asked. No network, no real
# GitHub, no real ~/.zeroe-agentic.

HERE=$(cd "$(dirname "$0")" && pwd -P)
NY="$HERE/2026-12-06-needs-you.py"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-needs-you-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
perms() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"; }   # mode bits: GNU stat, then macOS stat
has() { grep -qF -- "$2" "$1"; }          # has <file> <text>
hasnt() { ! grep -qF -- "$2" "$1"; }      # hasnt <file> <text>
count() { grep -cF -- "$2" "$1"; }        # count <file> <text>

export HOME="$TMP/home"
export ZEROE_AGENTIC_DIR="$HOME/.zeroe-agentic"
export NEEDS_YOU_TEST=1
export NEEDS_YOU_NOW="2026-12-06T22:00:00+05:30"
export GH_LOG="$TMP/gh.log"
LOG="$ZEROE_AGENTIC_DIR/needs-you.jsonl"
mkdir -p "$TMP/bin" "$HOME" "$TMP/project"

# The stand-in gh: only 'gh pr list ... --state merged' is answered; anything else fails.
cat > "$TMP/bin/gh" <<'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "$GH_LOG"
[ "$1 $2" = "pr list" ] || { echo "stub gh: not allowed: $*" >&2; exit 9; }
repo=""; prev=""
for a in "$@"; do [ "$prev" = "--repo" ] && repo=$a; prev=$a; done
case "$repo" in
  example-org/app)
    cat <<'JSON'
[{"number":41,"title":"Add the booking page","url":"https://github.com/example-org/app/pull/41","mergedAt":"2026-12-07T00:30:00Z","statusCheckRollup":[{"conclusion":"SUCCESS"},{"conclusion":"SKIPPED"}]},
 {"number":42,"title":"Fix the date picker [bad](https://evil.invalid)","url":"https://github.com/example-org/app/pull/42","mergedAt":"2026-12-07T01:00:00Z","statusCheckRollup":[{"conclusion":"FAILURE"}]},
 {"number":7,"title":"An old one","url":"https://github.com/example-org/app/pull/7","mergedAt":"2026-12-01T10:00:00Z","statusCheckRollup":[]}]
JSON
    ;;
  example-org/extra) echo '[]' ;;
  example-org/broken) echo "HTTP 404: Not Found" >&2; exit 1 ;;
  # Stands in for a round that is stopped while gh runs: it ends the script that called it.
  example-org/killed) kill -TERM "$PPID"; exit 1 ;;
  *) echo '[]' ;;
esac
STUB
chmod +x "$TMP/bin/gh"
# The stand-in orca, for the summary's usage section: `account list --json` answers from
# $TMP/usage.json when a check plants it, and fails otherwise, so no test reads the real usage.
cat > "$TMP/bin/orca" <<'STUB'
#!/bin/bash
D=$(cd "$(dirname "$0")/.." && pwd -P)
printf 'orca %s\n' "$*" >> "$D/orca.log"
[ "$1 $2" = "account list" ] && [ -f "$D/usage.json" ] && { cat "$D/usage.json"; exit 0; }
echo "stand-in orca: no usage" >&2; exit 1
STUB
chmod +x "$TMP/bin/orca"
export PATH="$TMP/bin:$PATH"

ny() { python3 -I "$NY" "$@"; }
touch "$TMP/before"
sleep 1

# ================= add and done

ny add --id "pr:example-org/app#40" --repo example-org/app --kind merge-rules-pr \
  --title "Change the worker rules" --link "https://github.com/example-org/app/pull/40" > "$TMP/out1"; rc=$?
check "add exits 0" test "$rc" = 0
check "add writes one add line" test "$(count "$LOG" '"event":"add"')" = 1
check "the folder is private (700)" test "$(perms "$ZEROE_AGENTIC_DIR")" = 700
check "the log is private (600)" test "$(perms "$LOG")" = 600

ny add --id "pr:example-org/app#40" --repo example-org/app --kind merge-rules-pr \
  --title "Something else" > "$TMP/out2"; rc=$?
check "add with the same id exits 0" test "$rc" = 0
check "add with the same id says nothing changed" has "$TMP/out2" "nothing changed"
check "add with the same id writes nothing" test "$(count "$LOG" '"event":"add"')" = 1

export NEEDS_YOU_NOW="2026-12-06T22:10:00+05:30"
ny add --id f-1 --repo example-org/app --kind failure --title "Checks fail after two fix rounds" >/dev/null
export NEEDS_YOU_NOW="2026-12-06T22:20:00+05:30"
ny add --id rel-1 --repo example-org/app --kind release --title "Release 1.2 is ready for prod" \
  --link "https://github.com/example-org/app/compare/prod...main" >/dev/null
ny add --id own-1 --repo example-org/app --kind owner-step --title "Sign in to Cloudflare" >/dev/null
ny add --id dec-1 --repo example-org/app --kind decision \
  --title "OQ-4: store holds in SQLite, decided by the project manager" >/dev/null
ny add --id dec-2 --repo example-org/other --kind decision --title "OQ-9: use the date library already in the repo" >/dev/null
ny add --id tmp-1 --repo example-org/app --kind owner-step --title "Approve the VPN prompt" >/dev/null

ny done --id tmp-1 > "$TMP/out3"; rc=$?
check "done exits 0" test "$rc" = 0
check "done writes a done line" test "$(count "$LOG" '"event":"done"')" = 1
ny done --id tmp-1 > "$TMP/out4"; rc=$?
check "done twice exits 0 and says already closed" bash -c "[ $rc = 0 ] && grep -q 'Already closed' '$TMP/out4'"
check "done twice writes nothing" test "$(count "$LOG" '"event":"done"')" = 1
ny add --id tmp-1 --repo example-org/app --kind owner-step --title "Approve the VPN prompt" > "$TMP/out5"
check "re-adding a closed id changes nothing" bash -c "grep -q 'closed' '$TMP/out5' && [ \$(grep -c '\"id\":\"tmp-1\"' '$LOG') = 2 ]"
ny done --id no-such-item 2> "$TMP/err0"; rc=$?
check "done on an unknown id is refused" bash -c "[ $rc = 1 ] && grep -q 'No item' '$TMP/err0'"

# ================= bad input refused

refused() {  # refused <expected text> <args...>   exit 1, message on stderr, log unchanged
  local want=$1; shift
  local before; before=$(wc -l < "$LOG")
  ny "$@" > /dev/null 2> "$TMP/err"; local rc=$?
  [ "$rc" = 1 ] && grep -qF -- "$want" "$TMP/err" && [ "$(wc -l < "$LOG")" = "$before" ]
}
check "unknown kind refused" refused "--kind must be one of" add --id x1 --repo a/b --kind urgent --title t
check "http link refused" refused "must start with https://" add --id x2 --repo a/b --kind release --title t --link http://example.invalid/x
check "javascript link refused" refused "must start with https://" add --id x3 --repo a/b --kind release --title t --link "javascript:alert%281%29"
check "link with a user name refused" refused "no user name" add --id x4 --repo a/b --kind release --title t --link "https://me@example.invalid/x"
check "link with a space refused" refused "no spaces" add --id x5 --repo a/b --kind release --title t --link "https://example.invalid/a b"
check "link with ) refused" refused "no ( or )" add --id x5b --repo a/b --kind release --title t --link "https://example.invalid/a)b"
check "link with ( refused" refused "no ( or )" add --id x5c --repo a/b --kind release --title t --link "https://example.invalid/a(b"
check "link with a tab refused" refused "no spaces" add --id x5d --repo a/b --kind release --title t --link "$(printf 'https://example.invalid/a\tb')"
check "title over 200 characters refused" refused "at most 200" add --id x6 --repo a/b --kind release --title "$(printf 'a%.0s' $(seq 1 201))"
check "empty title refused" refused "must not be empty" add --id x7 --repo a/b --kind release --title "  "
check "title with a newline refused" refused "one line" add --id x8 --repo a/b --kind release --title "$(printf 'two\nlines')"
check "bad repo refused" refused "--repo must be owner/name" add --id x9 --repo "a/b/c" --kind release --title t
check "repo of .. refused" refused "--repo must be owner/name" add --id x10 --repo "a/.." --kind release --title t
check "id with a space refused" refused "--id must be" add --id "a b" --repo a/b --kind release --title t
check "id with ../ start refused" refused "--id must be" add --id "../x" --repo a/b --kind release --title t
check "bad --since refused" refused "--since must be an ISO time" summary --since yesterday --preview
check "bad summary --repo refused" refused "--repo must be owner/name" summary --repo "x;rm" --preview
check "missing --title refused" bash -c "python3 -I '$NY' add --id y --repo a/b --kind release 2>/dev/null; [ \$? = 1 ]"
check "relative ZEROE_AGENTIC_DIR refused" bash -c "ZEROE_AGENTIC_DIR=rel python3 -I '$NY' list 2>&1 | grep -q 'absolute path'"

# ================= list grouping

ny list > "$TMP/list"
first_line() { grep -n -F -- "$2" "$1" | head -1 | cut -d: -f1; }
check "list shows the failure group" has "$TMP/list" "## Failed or stuck"
check "list shows pull requests waiting for a merge decision" has "$TMP/list" "## Pull requests waiting for a merge decision"
check "the old label is gone" hasnt "$TMP/list" "for you to merge"
check "the kinds table has the kit-behind row's id form (KIT-592)" \
  grep -qF -- '| `owner-step` | `owner-step:<owner/name>:kit-behind-<head12>`' "$HERE/SKILL.md"
check "list shows the release group" has "$TMP/list" "## Releases ready for prod"
check "list shows the owner-step group" has "$TMP/list" "## Steps only you can do"
check "list shows the decision group" has "$TMP/list" "## Decisions the project manager made"
check "each group appears once" test "$(grep -c '^## ' "$TMP/list")" = 5
check "a closed item is not listed" hasnt "$TMP/list" "VPN prompt"
check "groups in order: failures before pull requests before decisions" bash -c \
  "[ $(first_line "$TMP/list" 'Failed or stuck') -lt $(first_line "$TMP/list" 'waiting for a merge decision') ] && \
   [ $(first_line "$TMP/list" 'waiting for a merge decision') -lt $(first_line "$TMP/list" 'Decisions the') ]"
check "within a group, oldest first" bash -c \
  "[ $(first_line "$TMP/list" 'OQ-4') -lt $(first_line "$TMP/list" 'OQ-9') ]"
ny list --json > "$TMP/list.json"
check "list --json is valid and has 6 open items" bash -c "/usr/bin/jq -e 'length == 6' '$TMP/list.json'"

# ================= the alert rule

: > "$TMP/alerts"
export NEEDS_YOU_NOW="2026-12-06T22:30:00+05:30"
ny alert >> "$TMP/alerts"
check "a failure raises an alert" has "$TMP/alerts" "ALERT: Zeroe loop needs you"
check "the alert names the failure" has "$TMP/alerts" "Checks fail after two fix rounds"
check "the rules pull request alone raised no alert of its own" test "$(count "$TMP/alerts" 'Change the worker rules')" = 0
ny alert >> "$TMP/alerts"
check "the same items never alert twice" test "$(count "$TMP/alerts" 'NO ALERT: nothing blocking is new')" = 1
export NEEDS_YOU_NOW="2026-12-06T22:45:00+05:30"
ny add --id f-2 --repo example-org/app --kind failure --title "Build breaks on main" >/dev/null
ny add --id f-3 --repo example-org/app --kind failure --title "Worker stopped twice" >/dev/null
ny alert >> "$TMP/alerts"
check "a new failure inside the hour is held" has "$TMP/alerts" "one alert an hour"
export NEEDS_YOU_NOW="2026-12-06T23:31:00+05:30"
ny alert >> "$TMP/alerts"
check "after the hour, one alert covers both held failures" has "$TMP/alerts" "2 blocking"
check "three failures in the night gave exactly two alerts, never one per item" test "$(grep -c '^ALERT:' "$TMP/alerts")" = 2
check "every alert is one line under 200 characters" bash -c "awk 'length > 200 {bad=1} END {exit bad}' '$TMP/alerts'"
ny add --id pr-blocks --repo example-org/app --kind merge-rules-pr --title "Hook change holds up the queue" --blocking >/dev/null
export NEEDS_YOU_NOW="2026-12-07T00:40:00+05:30"
ny alert --json > "$TMP/alert.json"
check "a rules pull request marked --blocking does alert" bash -c "/usr/bin/jq -e '.alert == true and (.ids | index(\"pr-blocks\"))' '$TMP/alert.json'"

# ================= the morning summary

cat > "$TMP/project/APP_OPEN_ITEMS.md" <<'MD'
# Example app — Open Items Ledger

## Open — severity-ranked

### OQ-4 — Where holds are stored  · open question
Chose SQLite. **Owner decision:** decided by the project manager, 6 Dec.

### OQ-11 — Which icon set  · open question
Chose the set already in the repo. **Owner decision:** decided by the coordinator.

### APP-3 — Rate limits  · severity: low
Deferred. **Trigger:** first real traffic.

## Resolved (carried for the resolution trail)

### OQ-1 — Old choice — RESOLVED (session 2)
Decided by the project manager long ago.
MD
mkdir -p "$ZEROE_AGENTIC_DIR/coordinator/run_example1/queue"
printf '%s\n' '# spec' > "$ZEROE_AGENTIC_DIR/coordinator/run_example1/queue/01-add-the-export-button.md"
printf '%s\n' '# spec' > "$ZEROE_AGENTIC_DIR/coordinator/run_example1/queue/02-email-the-receipt.md"
find "$ZEROE_AGENTIC_DIR/coordinator" -type f -exec shasum {} + > "$TMP/coord.before"

# An item added and closed before the summary's start: its repo is not worth asking gh about.
export NEEDS_YOU_NOW="2026-12-06T06:00:00+05:30"
ny add --id stale-1 --repo example-org/stale --kind release --title "An old release" >/dev/null
ny done --id stale-1 >/dev/null

export NEEDS_YOU_NOW="2026-12-07T07:05:00+05:30"
ny due > "$TMP/due"; rc=$?
check "due says due after 7:00 with no summary today" bash -c "[ $rc = 0 ] && grep -qx due '$TMP/due'"

: > "$GH_LOG"
ny summary --since "2026-12-06T07:00:00+05:30" --repo example-org/extra --repo example-org/broken \
  --open-items "$TMP/project/APP_OPEN_ITEMS.md" > "$TMP/summary"; rc=$?
SUM="$ZEROE_AGENTIC_DIR/summaries/2026-12-07.md"
check "summary exits 0" test "$rc" = 0
check "summary saves a copy under summaries/" test -f "$SUM"
check "the saved copy is private (600)" test "$(perms "$SUM")" = 600
check "sections in order" bash -c "grep '^## ' '$SUM' | sed -e 's/^## //' -e 's/ (.*//' | tr '\n' ',' | grep -qx 'Needs you,Merged,Decisions the project manager made,Failed or stuck,Usage,Runs next,'"
check "needs you lists the rules pull request with its link" has "$SUM" "[Change the worker rules](https://github.com/example-org/app/pull/40)"
check "needs you lists the release and the owner step" bash -c "grep -q 'Release 1.2' '$SUM' && grep -q 'Sign in to Cloudflare' '$SUM'"
check "merged lists PR 41 with its link and checks passed" has "$SUM" "[#41 Add the booking page](https://github.com/example-org/app/pull/41), checks passed"
check "merged shows PR 42's checks failed" has "$SUM" "pull/42), checks failed"
check "a PR merged before --since is left out" hasnt "$SUM" "An old one"
check "a title cannot plant its own link" hasnt "$SUM" "](https://evil.invalid)"
check "gh was asked for every repo with an open item, plus --repo" bash -c \
  "grep -q -- '--repo example-org/app ' '$GH_LOG' && grep -q -- '--repo example-org/other ' '$GH_LOG' && grep -q -- '--repo example-org/extra ' '$GH_LOG'"
check "gh was not asked about a repo with nothing since the last summary" bash -c \
  "! grep -q -- '--repo example-org/stale ' '$GH_LOG'"
check "no temporary file is left in summaries/" bash -c "[ -z \"\$(find '$ZEROE_AGENTIC_DIR/summaries' -name '*.tmp')\" ]"
check "the summary line is in the log once" test "$(count "$LOG" '"event":"summary"')" = 1
check "gh was asked only for merged pull requests since the date" bash -c \
  "! grep -v -- '--state merged --search merged:>=2026-12-06' '$GH_LOG' | grep -q ."
check "a repo gh cannot read is reported, not fatal" has "$SUM" "example-org/broken: could not read merged pull requests"
check "decisions lists the decision items" bash -c "grep -q 'OQ-4: store holds in SQLite' '$SUM' && grep -q 'OQ-9' '$SUM'"
check "a Ledger entry decided by the coordinator is listed" has "$SUM" "OQ-11 — Which icon set"
check "a Ledger entry already shown as an item is not listed twice" test "$(count "$SUM" 'OQ-4')" = 1
check "a resolved Ledger entry is not listed" hasnt "$SUM" "Old choice"
check "an undecided Ledger entry is not listed" hasnt "$SUM" "Rate limits"
check "failed or stuck lists the failures" bash -c "grep -q 'Build breaks on main' '$SUM' && grep -q 'Worker stopped twice' '$SUM'"
check "runs next lists the coordinator queue" has "$SUM" "run_example1: 01-add-the-export-button; 02-email-the-receipt"
check "the coordinator folder was only read" bash -c "find '$ZEROE_AGENTIC_DIR/coordinator' -type f -exec shasum {} + | diff -q - '$TMP/coord.before'"
check "summary printed what it saved" has "$TMP/summary" "## Merged (2)"

ny list > "$TMP/list2"
check "decision items are closed once the summary showed them" hasnt "$TMP/list2" "OQ-4"
check "other items stay open after the summary" has "$TMP/list2" "Change the worker rules"
ny due > /dev/null; rc=$?
check "due says not due once today's summary is saved" test "$rc" = 1

export NEEDS_YOU_NOW="2026-12-07T09:00:00+05:30"
ny summary --preview > "$TMP/preview"
check "the next summary starts at the last one" has "$TMP/preview" "Since 7 Dec 2026 07:05."
check "a preview does not repeat closed decisions" has "$TMP/preview" "## Decisions the project manager made (0)"
lines_before=$(wc -l < "$LOG")
ny summary --preview > /dev/null
check "a preview writes nothing to the log" test "$(wc -l < "$LOG")" = "$lines_before"

export NEEDS_YOU_NOW="2026-12-07T06:30:00+05:30"
rm -f "$SUM"
ny due > /dev/null; rc=$?
check "due says not due before 7:00" test "$rc" = 1

check "with Remote Control's item closed, no phone note" hasnt "$TMP/preview" "not reaching your phone"
ny add --id owner-step:remote-control --repo example-org/app --kind owner-step \
  --title "Turn on Remote Control so phone alerts reach you" >/dev/null
ny summary --preview > "$TMP/preview2"
check "an old phone setup item no longer asks the owner to enable a second channel" hasnt "$TMP/preview2" "Remote Control"
ny done --id owner-step:remote-control >/dev/null

# ================= the summary shows both plans' usage (decision 53)

check "the summary has a Usage section" has "$TMP/preview2" "## Usage"
check "with no usage to read, the summary says so and goes on" has "$TMP/preview2" "Could not read usage"
# The real reading of 8 Dec 2026, through the stand-in orca.
cat > "$TMP/usage.json" <<'JSON'
{"ok": true, "result": {"rateLimits": {
  "claude": {"session": {"usedPercent": 32}, "weekly": {"usedPercent": 100, "resetsAt": 1765500000000},
             "extraUsage": {"enabled": true, "spent": 334.3, "spendLimit": 400}},
  "codex": {"session": {"usedPercent": 0}, "weekly": {"usedPercent": 3}, "extraUsage": null}}}}
JSON
ny summary --preview > "$TMP/preview-usage"
check "the summary shows Claude's figure, band and windows" has "$TMP/preview-usage" "- Claude: 100% (full; session 32%, weekly 100%"
check "the summary says credits could be spent" has "$TMP/preview-usage" "Extra usage on with room (spent 334.3 of 400): credits could be spent."
check "the summary shows Codex's usage" has "$TMP/preview-usage" "- Codex: 3% (normal; session 0%, weekly 3%). Extra usage not readable."
check "the summary asked orca for usage" grep -qx 'orca account list --json' "$TMP/orca.log"
# A stand-in file instead of orca.
printf '{"result": {"rateLimits": {"claude": {"session": {"usedPercent": 50}, "weekly": {"usedPercent": 20}, "extraUsage": {"enabled": false}}}}}\n' > "$TMP/usage-file.json"
cp "$TMP/orca.log" "$TMP/orca.log.before"
ny summary --preview --usage-from "$TMP/usage-file.json" > "$TMP/preview-usage2"
check "--usage-from: the summary uses the stand-in file" has "$TMP/preview-usage2" "- Claude: 50% (normal; session 50%, weekly 20%). Extra usage off."
check "--usage-from: a plan with no reading says so" has "$TMP/preview-usage2" "- Codex: no reading."
check "--usage-from: orca is not asked" cmp -s "$TMP/orca.log" "$TMP/orca.log.before"
ny summary --preview --usage-from "$TMP/no-such-file.json" > "$TMP/preview-usage3"
check "--usage-from a missing file: could not read usage, and the summary goes on" sh -c \
  "grep -q 'Could not read usage' '$TMP/preview-usage3' && grep -q '## Failed or stuck' '$TMP/preview-usage3'"
check "--usage-from with a control character is refused" refused "--usage-from must be a file path" \
  summary --preview --usage-from "$(printf 'a\tb')"
# --usage-line: the coordinator's weekly usage-by-role line, read from a file.
printf 'Usage by role, 7 days to 11 Dec 2026: 1.2M weighted (+10%% on the week before)\nsecond line not shown\n' \
  > "$TMP/usage-line.txt"
ny summary --preview --usage-from "$TMP/usage-file.json" --usage-line "$TMP/usage-line.txt" > "$TMP/preview-line"
check "--usage-line: the line shows in the Usage section" has "$TMP/preview-line" \
  "- Usage by role, 7 days to 11 Dec 2026: 1.2M weighted (+10% on the week before)"
check "--usage-line: only the first line of the file shows" hasnt "$TMP/preview-line" "second line not shown"
check "--usage-line: the line sits in the Usage section" sh -c \
  "awk '/^## Usage/{u=1} u && /^- Usage by role/{print; exit}' '$TMP/preview-line' | grep -q 'Usage by role'"
check "without --usage-line the summary is unchanged" sh -c \
  "grep -v '^- Usage by role' '$TMP/preview-line' | cmp -s - '$TMP/preview-usage2'"
ny summary --preview --usage-from "$TMP/usage-file.json" --usage-line "$TMP/no-such-line.txt" > "$TMP/preview-line2"
check "--usage-line with a missing file: a plain note, and the summary goes on" sh -c \
  "grep -q '^- Usage by role: the line could not be read.' '$TMP/preview-line2' && grep -q '## Failed or stuck' '$TMP/preview-line2'"
printf 'Usage [click](https://evil.invalid) \033[31mred\n' > "$TMP/usage-line-bad.txt"
ny summary --preview --usage-from "$TMP/usage-file.json" --usage-line "$TMP/usage-line-bad.txt" > "$TMP/preview-line3"
check "--usage-line: link syntax and control characters are cleaned" sh -c \
  "grep -q '^- Usage (click)(https://evil.invalid)' '$TMP/preview-line3' && ! grep -q \"\$(printf '\\033')\" '$TMP/preview-line3'"
ln -s "$TMP/usage-line.txt" "$TMP/usage-line-link.txt"
ny summary --preview --usage-from "$TMP/usage-file.json" --usage-line "$TMP/usage-line-link.txt" > "$TMP/preview-line4"
ny summary --preview --usage-from "$TMP/usage-file.json" --usage-line "$TMP" > "$TMP/preview-line5"
check "--usage-line reads only a plain file: not a link or a folder" sh -c \
  "grep -q 'the line could not be read' '$TMP/preview-line4' && grep -q 'the line could not be read' '$TMP/preview-line5' && ! grep -q '1.2M weighted' '$TMP/preview-line4'"
mkfifo "$TMP/usage-line-pipe"
# Run under a 20-second limit, so a summary held by the pipe fails the check instead of hanging the test.
python3 -I -c 'import subprocess, sys
try:
    with open(sys.argv[1], "w") as out:
        subprocess.run(sys.argv[2:], stdout=out, timeout=20)
except subprocess.TimeoutExpired:
    pass' "$TMP/preview-line6" python3 -I "$NY" summary --preview --usage-from "$TMP/usage-file.json" \
  --usage-line "$TMP/usage-line-pipe"
check "--usage-line: a named pipe is not read, and does not hold the summary" \
  grep -q 'the line could not be read' "$TMP/preview-line6"
check "--usage-line with a control character is refused" refused "--usage-line must be a file path" \
  summary --preview --usage-line "$(printf 'a\tb')"

# --person-checks: a project's open person checks, counted per project (KIT-188).
mkdir -p "$TMP/project/made-up-app/docs"
printf '%s\n' '# Person checks' '' '| Check | Owner | Due | Blocks release | Done |' '|---|---|---|---|---|' \
  '| <<WHAT TO CHECK>> | <<OWNER>> | <<YYYY-MM-DD>> | <<yes or no>> | |' \
  '| Try it on a real phone | owner-o | 2026-12-20 | yes | |' \
  '| Read the contract | owner-o | 2026-12-18 | no | 2026-12-17, fine |' \
  '| Check the copy | owner-p | 2026-12-21 | no | |' > "$TMP/project/made-up-app/docs/person-checks.md"
ny summary --preview --usage-from "$TMP/usage-file.json" \
  --person-checks "$TMP/project/made-up-app/docs/person-checks.md" --person-checks "$TMP/project/no-such.md" > "$TMP/preview-checks"
check "--person-checks: open checks counted per project, the blocking one named" has "$TMP/preview-checks" \
  "- made-up-app: 2 open, 1 blocking a release (Try it on a real phone)."
check "--person-checks: a missing file is named, and the summary goes on" sh -c \
  "grep -q 'could not read .*no-such.md' '$TMP/preview-checks' && grep -q '## Usage' '$TMP/preview-checks'"
check "without --person-checks there is no Person checks part" hasnt "$TMP/preview-line" "## Person checks"
ln -s "$TMP/project/made-up-app/docs/person-checks.md" "$TMP/project/checks-link.md"
ny summary --preview --usage-from "$TMP/usage-file.json" --person-checks "$TMP/project/checks-link.md" > "$TMP/preview-checks2"
check "--person-checks reads only a plain file, not a link" sh -c \
  "grep -q 'could not read' '$TMP/preview-checks2' && ! grep -q '2 open' '$TMP/preview-checks2'"
check "--person-checks with a control character is refused" refused "--person-checks must be a file path" \
  summary --preview --person-checks "$(printf 'a\tb')"
rm -f "$TMP/usage.json"

# A summary with no coordinator folder skips "Runs next".
mkdir -p "$TMP/other/.zeroe-agentic"
ZEROE_AGENTIC_DIR="$TMP/other/.zeroe-agentic" python3 -I "$NY" summary --preview > "$TMP/noqueue"
check "with no coordinator folder, Runs next is skipped" hasnt "$TMP/noqueue" "Runs next"

# ================= damaged lines in the list file are skipped, never fatal

D="$TMP/other/damaged/.zeroe-agentic"
mkdir -p "$D"
cat > "$D/needs-you.jsonl" <<'JSONL'
{"v":1,"event":"add","id":"good-1","repo":"example-org/app","kind":"release","title":"GOOD item","link":null,"blocking":false,"ts":"2026-12-06T16:00:00Z"}
this line is not JSON
{"v":1,"event":"add","id":"no-title","repo":"example-org/app","kind":"release","ts":"2026-12-06T16:00:00Z"}
{"v":1,"event":"add","repo":"example-org/app","kind":"release","title":"NOID item","ts":"2026-12-06T16:00:00Z"}
{"v":1,"event":"add","id":"no-ts","repo":"example-org/app","kind":"release","title":"NOTS item"}
{"v":1,"event":"add","id":"bad-kind","repo":"example-org/app","kind":"urgent","title":"BADKIND item","ts":"2026-12-06T16:00:00Z"}
{"v":1,"event":"add","id":"bad-repo","repo":"a/b/c","kind":"failure","title":"BADREPO item","ts":"2026-12-06T16:00:00Z"}
{"v":1,"event":"add","id":"bad-link","repo":"example-org/app","kind":"release","title":"BADLINK item","link":"https://example.invalid/a)b","ts":"2026-12-06T16:00:00Z"}
{"v":1,"event":"add","id":"http-link","repo":"example-org/app","kind":"release","title":"HTTPLINK item","link":"http://example.invalid/x","ts":"2026-12-06T16:00:00Z"}
{"v":1,"event":"alert","ts":"not a time","ids":["good-1"]}
{"v":1,"event":"summary","ts":12}
JSONL
dy() { ZEROE_AGENTIC_DIR="$D" python3 -I "$NY" "$@"; }
export NEEDS_YOU_NOW="2026-12-07T08:00:00+05:30"
dy list > "$TMP/out-dlist" 2> "$TMP/err-dlist"; rc=$?
check "list with damaged lines exits 0" test "$rc" = 0
check "list with damaged lines prints no traceback" hasnt "$TMP/err-dlist" "Traceback"
check "list still shows the whole item" has "$TMP/out-dlist" "GOOD item"
check "list says in one line how many lines were skipped" test "$(count "$TMP/out-dlist" 'Skipped 10 damaged lines in needs-you.jsonl')" = 1
check "an add with a bad repo in the file is skipped" hasnt "$TMP/out-dlist" "BADREPO"
check "an add with a bad link in the file is skipped" bash -c "! grep -q -e BADLINK -e HTTPLINK '$TMP/out-dlist'"
check "an add with an unknown kind or a missing field is skipped" bash -c "! grep -q -e BADKIND -e NOID -e NOTS '$TMP/out-dlist'"
dy list --json > "$TMP/out-djson" 2> "$TMP/err-djson"
check "list --json stays valid, with the count on stderr" bash -c \
  "/usr/bin/jq -e 'length == 1' '$TMP/out-djson' && grep -q 'Skipped 10' '$TMP/err-djson'"
dy summary --preview > "$TMP/out-dsum" 2> "$TMP/err-dsum"; rc=$?
check "summary with damaged lines exits 0 and says how many were skipped" bash -c \
  "[ $rc = 0 ] && grep -q 'Skipped 10 damaged lines' '$TMP/out-dsum' && ! grep -q Traceback '$TMP/err-dsum'"
dy alert > "$TMP/out-dalert" 2> "$TMP/err-dalert"; rc=$?
check "alert with damaged lines exits 0" bash -c "[ $rc = 0 ] && ! grep -q Traceback '$TMP/err-dalert'"
dy due > /dev/null 2> "$TMP/err-ddue"
check "due with damaged lines prints no traceback" hasnt "$TMP/err-ddue" "Traceback"

# ================= a valid ISO time at the edge of the date range is a damaged line
# These parse, but turning them into UTC or local time (or adding the alert hour) overflows.
X="$TMP/other/edge/.zeroe-agentic"
mkdir -p "$X"
cat > "$X/needs-you.jsonl" <<'JSONL'
{"v":1,"event":"add","id":"good-2","repo":"example-org/app","kind":"release","title":"GOOD item","link":null,"blocking":false,"ts":"2026-12-06T16:00:00Z"}
{"v":1,"event":"add","id":"edge-low","repo":"example-org/app","kind":"failure","title":"EDGELOW item","link":null,"blocking":false,"ts":"0001-01-01T00:00:00+14:00"}
{"v":1,"event":"add","id":"edge-high","repo":"example-org/app","kind":"release","title":"EDGEHIGH item","link":null,"blocking":false,"ts":"9999-12-31T23:59:59-14:00"}
{"v":1,"event":"summary","ts":"0001-01-01T00:00:00+14:00","since":"0001-01-01T00:00:00+14:00","file":"x.md"}
{"v":1,"event":"alert","ts":"9999-12-31T23:30:00+00:00","ids":["good-2"]}
JSONL
xy() { ZEROE_AGENTIC_DIR="$X" python3 -I "$NY" "$@"; }
export NEEDS_YOU_NOW="2026-12-07T08:00:00+05:30"
xy list > "$TMP/out-xlist" 2> "$TMP/err-xlist"; rc=$?
check "list with edge-of-range times exits 0 with no traceback" bash -c "[ $rc = 0 ] && ! grep -q Traceback '$TMP/err-xlist'"
check "list skips the four edge-of-range lines and keeps the whole one" bash -c \
  "grep -q 'GOOD item' '$TMP/out-xlist' && grep -q 'Skipped 4 damaged lines' '$TMP/out-xlist' && ! grep -q EDGE '$TMP/out-xlist'"
xy summary --preview > "$TMP/out-xsum" 2> "$TMP/err-xsum"; rc=$?
check "summary with edge-of-range times exits 0 with no traceback" bash -c "[ $rc = 0 ] && ! grep -q Traceback '$TMP/err-xsum'"
xy due > /dev/null 2> "$TMP/err-xdue"; rc=$?
check "due with edge-of-range times answers (due) with no traceback" bash -c "[ $rc = 0 ] && ! grep -q Traceback '$TMP/err-xdue'"
xy alert > "$TMP/out-xalert" 2> "$TMP/err-xalert"; rc=$?
check "alert with an edge-of-range alert time exits 0 with no traceback" bash -c "[ $rc = 0 ] && ! grep -q Traceback '$TMP/err-xalert'"
xy summary --since "0001-01-01T00:00:00+14:00" --preview > /dev/null 2> "$TMP/err-xsince"; rc=$?
check "an edge-of-range --since is refused, with no traceback" bash -c \
  "[ $rc = 1 ] && grep -q 'too close to the first or last date' '$TMP/err-xsince' && ! grep -q Traceback '$TMP/err-xsince'"

# ================= an early summary does not take the morning one's place

E="$TMP/other/early/.zeroe-agentic"
ey() { ZEROE_AGENTIC_DIR="$E" python3 -I "$NY" "$@"; }
export NEEDS_YOU_NOW="2026-12-07T06:30:00+05:30"
ey add --id e-1 --repo example-org/extra --kind release --title "Release ready" >/dev/null
ey summary > /dev/null; rc=$?
check "a summary saved at 6:30 exits 0" test "$rc" = 0
export NEEDS_YOU_NOW="2026-12-07T07:05:00+05:30"
ey due > "$TMP/out-edue"; rc=$?
check "a summary saved before 7:00 leaves the morning summary due" bash -c "[ $rc = 0 ] && grep -qx due '$TMP/out-edue'"
ey summary > /dev/null
ey due > /dev/null; rc=$?
check "once the morning summary is saved, it is not due" test "$rc" = 1
check "the morning summary does not overwrite the early one" bash -c \
  "[ -f '$E/summaries/2026-12-07.md' ] && [ -f '$E/summaries/2026-12-07-0705.md' ]"
ey summary --preview > /dev/null
export NEEDS_YOU_NOW="2026-12-08T07:10:00+05:30"
ey due > /dev/null; rc=$?
check "the next day it is due again" test "$rc" = 0

# ================= summaries saved in the same minute never replace each other
M="$TMP/other/minute/.zeroe-agentic"
my() { ZEROE_AGENTIC_DIR="$M" python3 -I "$NY" "$@"; }
export NEEDS_YOU_NOW="2026-12-07T07:05:00+05:30"
my add --id m-1 --repo example-org/extra --kind release --title "Release ready" >/dev/null
my summary > /dev/null
my summary > /dev/null
my summary > "$TMP/out-msum3"; rc=$?
check "a third summary in the same minute exits 0" test "$rc" = 0
check "three summaries in one minute leave three files" bash -c \
  "[ -f '$M/summaries/2026-12-07.md' ] && [ -f '$M/summaries/2026-12-07-0705.md' ] && [ -f '$M/summaries/2026-12-07-0705-2.md' ] && [ \$(ls '$M/summaries' | wc -l) = 3 ]"
check "the log names each file once" bash -c \
  "[ \$(grep -c '\"file\":\"2026-12-07.md\"' '$M/needs-you.jsonl') = 1 ] && [ \$(grep -c '\"file\":\"2026-12-07-0705.md\"' '$M/needs-you.jsonl') = 1 ] && [ \$(grep -c '\"file\":\"2026-12-07-0705-2.md\"' '$M/needs-you.jsonl') = 1 ]"
check "the third says where it saved" has "$TMP/out-msum3" "summaries/2026-12-07-0705-2.md"

# ================= a failure during the summary leaves no half-written state

G="$TMP/other/ghfail/.zeroe-agentic"
gy() { ZEROE_AGENTIC_DIR="$G" python3 -I "$NY" "$@"; }
export NEEDS_YOU_NOW="2026-12-07T07:30:00+05:30"
gy add --id g-1 --repo example-org/killed --kind decision --title "OQ-2: a decision to show" >/dev/null
cp "$G/needs-you.jsonl" "$TMP/out-glog.before"
gy summary > "$TMP/out-gsum" 2> "$TMP/err-gsum"; rc=$?
check "a summary stopped while gh runs does not exit 0" test "$rc" != 0
check "a summary stopped while gh runs leaves the log as it was" cmp -s "$G/needs-you.jsonl" "$TMP/out-glog.before"
check "a summary stopped while gh runs saves no file, not even a temporary one" bash -c \
  "[ -z \"\$(find '$G' -path '*summaries*' -type f)\" ]"
check "after it, the decision item is still open and the summary still due" bash -c \
  "ZEROE_AGENTIC_DIR='$G' python3 -I '$NY' list | grep -q 'OQ-2' && ZEROE_AGENTIC_DIR='$G' python3 -I '$NY' due >/dev/null"

# The copy cannot be saved (summaries/ is a link): refused before the log changes.
H="$TMP/other/nosave/.zeroe-agentic"
mkdir -p "$H" "$TMP/other/elsewhere"
ln -s "$TMP/other/elsewhere" "$H/summaries"
ZEROE_AGENTIC_DIR="$H" python3 -I "$NY" add --id h-1 --repo example-org/extra --kind decision --title "OQ-3: another" >/dev/null
cp "$H/needs-you.jsonl" "$TMP/out-hlog.before"
ZEROE_AGENTIC_DIR="$H" python3 -I "$NY" summary > /dev/null 2> "$TMP/err-hsum"; rc=$?
check "a summary whose copy cannot be saved is refused" bash -c "[ $rc = 1 ] && grep -q refused '$TMP/err-hsum'"
check "a refused summary leaves the log as it was" cmp -s "$H/needs-you.jsonl" "$TMP/out-hlog.before"
check "a refused summary writes nothing through the link" test -z "$(ls -A "$TMP/other/elsewhere")"

# ================= KIT-140: the owner’s queue first, oldest first, with what each holds up; and gaps
# A folder of its own, so the checks above are not changed. The queue files' depends_on: are read
# with the coordinate skill's own parser; the gap log is the one round-state writes.
K="$TMP/other/kit140/.zeroe-agentic"
kny() { ZEROE_AGENTIC_DIR="$K" python3 -I "$NY" "$@"; }
mkdir -p "$K/coordinator/run_k1/queue/started" "$K/coordinator/run_k2/queue"
KQ="$K/coordinator/run_k1/queue"
printf -- '---\ntitle: Waits for 71\nfiles: a.txt (new)\ndepends_on: https://github.com/example-org/k140/pull/71\n---\nspec\n' > "$KQ/001-waits.md"
printf -- '---\ntitle: Two waits\nfiles: b.txt (new)\ndepends_on: https://github.com/Example-Org/k140/pull/71/, `https://github.com/example-org/k140/pull/72`\n---\nspec\n' > "$KQ/002-two.md"
printf -- '---\ntitle: Free\nfiles: c.txt (new)\n---\nspec\n' > "$KQ/003-free.md"
printf -- '---\ntitle: Started already\nfiles: d.txt\ndepends_on: https://github.com/example-org/k140/pull/71\n---\nspec\n' > "$KQ/started/000-old.md"
printf -- '---\ntitle: Other run\nfiles: e.txt (new)\ndepends_on: https://github.com/example-org/k140/pull/72\n---\nspec\n' > "$K/coordinator/run_k2/queue/001-other.md"
# Links are named but never read: a queue file and a gap log that are links to files elsewhere.
printf -- '---\ntitle: Linked\nfiles: f.txt (new)\ndepends_on: https://github.com/example-org/k140/pull/71\n---\nspec\n' > "$TMP/other/k140-linked.md"
ln -s "$TMP/other/k140-linked.md" "$KQ/004-linked.md"
printf '%s\n' '{"v":1,"from":"2026-12-06T22:00:00Z","to":"2026-12-06T23:00:00Z","minutes":60,"seen_at":"heartbeat"}' > "$TMP/other/k140-gaps.jsonl"
ln -s "$TMP/other/k140-gaps.jsonl" "$K/coordinator/run_k2/gaps.jsonl"
NEEDS_YOU_NOW="2026-12-07T01:00:00+05:30" kny add --id owner-step:k140-cloudflare --repo example-org/k140 --kind owner-step \
  --title "Sign in to Cloudflare for the K140 test" >/dev/null
NEEDS_YOU_NOW="2026-12-07T02:00:00+05:30" kny add --id "pr:example-org/k140#71" --repo example-org/k140 --kind merge-rules-pr \
  --title "Guard refuses the merge of PR 71" --blocking >/dev/null
NEEDS_YOU_NOW="2026-12-07T03:00:00+05:30" kny add --id release:example-org/k140:2026-12-07 --repo example-org/k140 --kind release \
  --title "Release K140" --link "https://github.com/example-org/k140/pull/72" >/dev/null
NEEDS_YOU_NOW="2026-12-07T03:30:00+05:30" kny add --id failure:example-org/k140:t1 --repo example-org/k140 --kind failure \
  --title "K140 failure stays in its own section" >/dev/null
# The gap log: one gap inside the summary's window, one before it, one damaged line.
{
  printf '%s\n' '{"v":1,"from":"2026-12-06T20:00:00Z","to":"2026-12-06T21:35:00Z","minutes":95,"seen_at":"heartbeat"}'
  printf '%s\n' '{"v":1,"from":"2026-12-05T10:00:00Z","to":"2026-12-05T11:00:00Z","minutes":60,"seen_at":"heartbeat"}'
  printf '%s\n' 'not json at all'
} > "$K/coordinator/run_k1/gaps.jsonl"
find "$K/coordinator" -type f -exec shasum {} + > "$TMP/out-k140-coord.before"
NEEDS_YOU_NOW="2026-12-07T07:10:00+05:30" kny summary --preview --since "2026-12-06T07:00:00+05:30" \
  --usage-from "$TMP/no-such-usage.json" > "$TMP/out-k140-sum"; rc=$?
KS="$TMP/out-k140-sum"
check "KIT-140: the summary runs" test "$rc" = 0
check "KIT-140: the summary opens with Needs you" bash -c "grep '^## ' '$KS' | head -1 | grep -q '^## Needs you (3)'"
check "KIT-140: Needs you is oldest first across kinds (owner step, pull request, release)" bash -c \
  "sed -n '/^## Needs you/,/^## Merged/p' '$KS' | grep '^- ' | awk '/Cloudflare/{a=NR} /PR 71/{b=NR} /Release K140/{c=NR} END{exit !(NR==3 && a==1 && b==2 && c==3)}'"
check "KIT-140: each line names its kind, and blocking when it blocks" bash -c \
  "grep -q 'Sign in to Cloudflare for the K140 test, since 7 Dec 2026 01:00 (step only you can do)' '$KS' && grep -q 'Guard refuses the merge of PR 71, since 7 Dec 2026 02:00 (pull request waiting for a merge decision, blocking)' '$KS'"
check "KIT-140: a pull request item holds up the tasks whose depends_on names it (case, slash and backticks aside)" \
  has "$KS" "  - Holds up: run_k1: 001-waits (Waits for 71); run_k1: 002-two (Two waits)"
check "KIT-140: an item's link matches depends_on too, across runs" \
  has "$KS" "  - Holds up: run_k1: 002-two (Two waits); run_k2: 001-other (Other run)"
check "KIT-140: a step nothing waits on says so" bash -c \
  "grep -A1 'Sign in to Cloudflare for the K140 test' '$KS' | grep -q '  - Holds up: nothing in the queue.'"
check "KIT-140: a task already started (queue/started/) holds nothing up" hasnt "$KS" "000-old"
check "KIT-140: failures stay out of Needs you" bash -c \
  "! sed -n '/^## Needs you/,/^## Merged/p' '$KS' | grep -q 'K140 failure'"
check "KIT-140: the gap section sits after Failed or stuck, before Usage" bash -c \
  "grep '^## ' '$KS' | sed -e 's/^## //' -e 's/ (.*//' | tr '\n' ',' | grep -qx 'Needs you,Merged,Decisions the project manager made,Failed or stuck,Gaps in the rounds,Usage,Runs next,'"
check "KIT-140: a planted gap is listed with its length and times" \
  has "$KS" "- run_k1: no step for 95 minutes, 7 Dec 2026 01:30 to 7 Dec 2026 03:05 (the Mac asleep, a long step, or the round stuck)."
check "KIT-140: a gap before the summary's start is left out, a damaged line skipped" bash -c \
  "[ \"\$(sed -n '/^## Gaps in the rounds/,/^## Usage/p' '$KS' | grep -c '^- ')\" = 1 ] && grep -q '^## Gaps in the rounds (1)' '$KS'"
check "KIT-140: runs next still lists the queue by name" has "$KS" "- run_k1: 001-waits; 002-two; 003-free"
check "KIT-140: a queue file that is a link is named in Runs next but its depends_on is not read" bash -c \
  "grep -q '003-free; 004-linked' '$KS' && ! grep 'Holds up' '$KS' | grep -q '004-linked'"
check "KIT-140: a gap log that is a link is not read" hasnt "$KS" "run_k2: no step"
check "KIT-140: the queue and gap log were only read" bash -c \
  "find '$K/coordinator' -type f -exec shasum {} + | diff -q - '$TMP/out-k140-coord.before'"
check "KIT-140: loading the coordinate parser left no __pycache__ in the plugin" bash -c \
  "[ -z \"\$(find '$HERE/..' -name __pycache__ -newer '$TMP/before')\" ]"
# With no gap in the window the section is left out.
NEEDS_YOU_NOW="2026-12-07T07:10:00+05:30" kny summary --preview --since "2026-12-07T05:00:00+05:30" \
  --usage-from "$TMP/no-such-usage.json" > "$TMP/out-k140-nogap"
check "KIT-140: no gap since the start, no gap section" hasnt "$TMP/out-k140-nogap" "Gaps in the rounds"

# ================= the client update (G47): a draft, the internal-terms scan, the weekly item

CU="$TMP/project/cu"
mkdir -p "$CU/clean" "$CU/jargon" "$CU/digest/docs/digests" "$CU/empty"
printf '%s\n' '# Changelog' '' '## [Unreleased]' '- Not out yet: the export page' '' \
  '## [1.2.0] - 2026-12-10' '### Added' '- You can now book a room from your phone.' \
  '- Bookings show the room photo.' '' '## [1.1.0] - 2026-11-01' '- An older change from last month' \
  > "$CU/clean/CHANGELOG.md"
printf '%s\n' '# Changelog' '' '## 1.3.0 (2026-12-11)' '- A worker fixed the date picker in PR #12.' \
  '- The calendar view is rounded and every prerequisite check is done.' > "$CU/jargon/CHANGELOG.md"
printf '%s\n' '# Changelog' '' '## 1.3.0 (2026-12-11)' \
  '- The calendar view is rounded and every prerequisite check is done.' > "$CU/clean2-CHANGELOG.md"
mkdir -p "$CU/clean2" && cp "$CU/clean2-CHANGELOG.md" "$CU/clean2/CHANGELOG.md"
printf '%s\n' '# Sample — Digest' '' '**Key accomplishments:**' '- Room search is faster.' '' \
  '**Remaining priorities:**' '- Add the waiting list.' '' '## Advanced this window' \
  > "$CU/digest/docs/digests/digest-2026-12-06_to_2026-12-13.md"
cun() { NEEDS_YOU_NOW="2026-12-13T10:00:00+05:30" python3 -I "$NY" client-update "$@"; }

cun --repo "$CU/clean" > "$TMP/out-cu-clean" 2> "$TMP/err-cu-clean"; rc=$?
check "client update: a clean draft exits 0 and flags nothing" bash -c "[ $rc = 0 ] && [ ! -s '$TMP/err-cu-clean' ]"
check "client update: the draft has the template's four sections, in order" bash -c \
  "grep '^## ' '$TMP/out-cu-clean' | tr '\n' ',' | grep -qx '## What shipped,## What comes next,## What we need from you,## Risks,'"
check "client update: what shipped comes from the CHANGELOG entries since the date" bash -c \
  "grep -qx -- '- You can now book a room from your phone.' '$TMP/out-cu-clean' && grep -qx -- '- Bookings show the room photo.' '$TMP/out-cu-clean'"
check "client update: an undated (Unreleased) entry and an older one are left out" bash -c \
  "! grep -q 'Not out yet' '$TMP/out-cu-clean' && ! grep -q 'older change' '$TMP/out-cu-clean'"
cun --repo "$CU/clean" --since 2026-10-01 > "$TMP/out-cu-since"
check "client update: --since reaches back to older entries" has "$TMP/out-cu-since" "An older change from last month"

cun --repo "$CU/jargon" > "$TMP/out-cu-jargon" 2> "$TMP/err-cu-jargon"; rc=$?
check "client update: a release note with 'worker' and 'PR #12' exits non-zero" test "$rc" = 2
check "client update: each internal term is printed with its line" bash -c \
  "grep -q 'internal term: line [0-9]*: worker: - A worker fixed' '$TMP/err-cu-jargon' && grep -q 'internal term: line [0-9]*: PR: - A worker fixed' '$TMP/err-cu-jargon'"
check "client update: 'rounded' and 'prerequisite' are not flagged (whole words)" bash -c \
  "! grep -q 'calendar view' '$TMP/err-cu-jargon'"
cun --repo "$CU/clean2" > /dev/null 2> "$TMP/err-cu-clean2"; rc=$?
check "client update: a draft with only 'rounded' and 'prerequisite' exits 0" bash -c "[ $rc = 0 ] && [ ! -s '$TMP/err-cu-clean2' ]"

printf '%s\n' 'The coordinator merged it.' 'Two Sessions, see KIT-77 and decision 42.' 'A Pull Request went through CI.' \
  'Decisions were made; the reviewers met.' > "$CU/scan-me.md"
cun --scan "$CU/scan-me.md" 2> "$TMP/err-cu-scan" >/dev/null; rc=$?
check "client update: --scan flags any case and the listed forms, exit 2" bash -c \
  "[ $rc = 2 ] && for t in coordinator merge session KIT- 'decision <number>' 'pull request' CI reviewer; do grep -qF \": \$t: \" '$TMP/err-cu-scan' || exit 1; done"
check "client update: 'Decisions' with no number is not flagged" bash -c "! grep -q 'decision <number>: Decisions were' '$TMP/err-cu-scan'"
cun --scan "$HERE/../../templates/project/docs/2026-12-13-client-update.md" > "$TMP/out-cu-tpl" 2>&1; rc=$?
check "client update: the starter template itself has no internal terms" test "$rc" = 0

cun --repo "$CU/digest" > "$TMP/out-cu-digest"
check "client update: the Ledger digest's accomplishments go under what shipped" bash -c \
  "sed -n '/^## What shipped/,/^## What comes next/p' '$TMP/out-cu-digest' | grep -q 'Room search is faster.'"
check "client update: the digest's priorities go under what comes next" bash -c \
  "sed -n '/^## What comes next/,/^## What we need/p' '$TMP/out-cu-digest' | grep -q 'Add the waiting list.'"
cun --repo "$CU/empty" > "$TMP/out-cu-empty"; rc=$?
check "client update: no CHANGELOG still gives a draft with prompts, exit 0" bash -c \
  "[ $rc = 0 ] && grep -q 'no CHANGELOG.md found' '$TMP/out-cu-empty' && grep -q '^## Risks' '$TMP/out-cu-empty'"
ln -s "$CU/clean/CHANGELOG.md" "$CU/empty/CHANGELOG.md"
cun --repo "$CU/empty" > "$TMP/out-cu-link"
check "client update: a CHANGELOG that is a link is not read" hasnt "$TMP/out-cu-link" "book a room"
cun --repo "$CU/no-such" 2> "$TMP/err-cu-bad"; rc=$?
check "client update: a missing folder is refused, exit 1" test "$rc" = 1

# The weekly item: its own folder, so the list checks above stay as they were.
W="$TMP/other/cu-home"
wk() { ZEROE_AGENTIC_DIR="$W" NEEDS_YOU_NOW="$1" python3 -I "$NY" client-update-weekly --repo example-org/app; }
wk "2026-12-07T09:30:00+05:30" > "$TMP/out-cu-w1"; rc1=$?
wk "2026-12-08T09:00:00+05:30" > "$TMP/out-cu-w2"; rc2=$?
wk "2026-12-13T23:00:00+05:30" > "$TMP/out-cu-w3"; rc3=$?
check "weekly client update: added once, not again in the same week" bash -c \
  "[ $rc1 = 0 ] && [ $rc2 = 1 ] && [ $rc3 = 1 ] && grep -q '^not due' '$TMP/out-cu-w2'"
check "weekly client update: one owner-step item with the week's id and the plain title" bash -c \
  "[ \"\$(grep -c 'owner-step:client-update:example-org/app:2026-W50' '$W/needs-you.jsonl')\" = 1 ] && grep -q '\"kind\":\"owner-step\"' '$W/needs-you.jsonl' && grep -q 'Client update draft ready to edit and send' '$W/needs-you.jsonl'"
wk "2026-12-14T09:00:00+05:30" > "$TMP/out-cu-w4"; rc4=$?
check "weekly client update: within 7 days of the last, a new week still waits" test "$rc4" = 1
wk "2026-12-14T09:30:00+05:30" > "$TMP/out-cu-w5"; rc5=$?
wk "2026-12-15T09:00:00+05:30" > /dev/null; rc6=$?
check "weekly client update: a week later it is added again, with the new week's id, once" bash -c \
  "[ $rc5 = 0 ] && [ $rc6 = 1 ] && grep -q 'owner-step:client-update:example-org/app:2026-W51' '$W/needs-you.jsonl' && [ \"\$(grep -c '\"event\":\"add\"' '$W/needs-you.jsonl')\" = 2 ]"
ZEROE_AGENTIC_DIR="$W" NEEDS_YOU_NOW="2026-12-15T09:00:00+05:30" python3 -I "$NY" list > "$TMP/list-cu"
check "weekly client update: the item shows under Steps only you can do" bash -c \
  "grep -A3 '^## Steps only you can do' '$TMP/list-cu' | grep -q 'Client update draft ready to edit and send'"
ZEROE_AGENTIC_DIR="$W" python3 -I "$NY" client-update-weekly --repo 'not a repo' 2> /dev/null; rc=$?
check "weekly client update: a repo that is not owner/name is refused" test "$rc" = 1
check "weekly client update: only the log is written in its folder" bash -c \
  "[ -z \"\$(cd '$W' && find . -type f ! -path './needs-you.jsonl')\" ]"

# ================= nothing written outside the folder

ln -s "$TMP/outside.jsonl" "$TMP/other/.zeroe-agentic/needs-you.jsonl"
ZEROE_AGENTIC_DIR="$TMP/other/.zeroe-agentic" python3 -I "$NY" add --id z --repo a/b --kind release --title t 2> "$TMP/err"; rc=$?
check "a log that is a link is refused" bash -c "[ $rc = 1 ] && grep -q 'link' '$TMP/err' && [ ! -e '$TMP/outside.jsonl' ]"
outside=$(find "$TMP" -newer "$TMP/before" -type f \
  ! -path "$ZEROE_AGENTIC_DIR/*" ! -path "$TMP/other/*" ! -path "$TMP/project/*" ! -path "$TMP/bin/*" \
  ! -name 'out*' ! -name 'err*' ! -name 'list*' ! -name 'alert*' ! -name 'summary' ! -name 'preview*' \
  ! -name 'noqueue' ! -name 'due' ! -name 'gh.log' ! -name 'coord.before' ! -name 'orca.log*' ! -name 'usage*.json' ! -name 'usage*.txt')
check "nothing was written outside ZEROE_AGENTIC_DIR" test -z "$outside"
[ -n "$outside" ] && printf 'written outside: %s\n' "$outside"
check "nothing in the folder but the log, summaries and the read-only coordinator queue" bash -c \
  "[ -z \"\$(cd '$ZEROE_AGENTIC_DIR' && find . -type f ! -path './needs-you.jsonl' ! -path './summaries/*.md' ! -path './coordinator/*')\" ]"

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$fails check(s) wrong."; exit 1
