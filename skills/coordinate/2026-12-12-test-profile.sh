#!/bin/sh
# Tests the profile reader's setup-repo source (2026-12-11-profile.py; decision 90, KIT-195):
# the profile read from the prod copy of the setup repo the local profile names, falling back to
# the local profile. The reader's limits and defaults are tested in 2026-12-08-test-usage.sh.
# Everything it writes is under a temp folder it makes and removes; it never pushes.
HERE=$(cd "$(dirname "$0")" && pwd)
PROFILE="$HERE/2026-12-11-profile.py"
PY=$(command -v python3) || { echo "python3 not found"; exit 1; }
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
check() { if eval "$2"; then ok; else bad "$1"; fi; }

Z="$T/zeroe"
mkdir -p "$Z"
show() { ZEROE_AGENTIC_DIR="$Z" "$PY" -I "$PROFILE" show > "$T/p.json"; }
get() { ZEROE_AGENTIC_DIR="$Z" "$PY" -I "$PROFILE" get "$1"; }
f() { "$PY" -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    d = d[k]
print("null" if d is None else json.dumps(d) if isinstance(d, (list, dict)) else d)' "$T/p.json" "$1"; }
setting() { "$PY" -I -c 'import json,sys; v=json.load(open(sys.argv[1]))["settings"][sys.argv[2]]; print("null" if v is None else v)' "$T/p.json" "$1"; }
items() { "$PY" -I -c 'import json,sys; print(" ".join(i["id"].rsplit(":",1)[0] for i in json.load(open(sys.argv[1]))["needs_you"]))' "$T/p.json"; }
g() { env -u GIT_DIR -u GIT_WORK_TREE git -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -C "$@"; }

# A made-up setup repo: profile.json on main, a prod branch, origin/prod as a remote-tracking ref.
R="$T/setup"
mkdir -p "$R"
g "$R" init -q -b main
g "$R" remote add origin https://github.com/example-person/example-kit.git
printf '{"owner": {"name": "Practice Person"}, "limits": {"maxWorkers": 2}}\n' > "$R/profile.json"
g "$R" add profile.json
g "$R" commit -q -m "Add the practice profile"
g "$R" update-ref refs/remotes/origin/prod "$(g "$R" rev-parse HEAD)"
local_profile() { printf '{"owner": {"name": "Local Person"}, "limits": {"maxWorkers": 5}%s}\n' "$1" > "$Z/profile.json"; }
entry() { printf ', "setupRepo": {"repo": "%s", "path": "%s"}' "$1" "$2"; }

# 1. No setupRepo: the local profile, as before.
local_profile ""
show
check "no setupRepo: source is local" '[ "$(f source.kind)" = local ]'
check "no setupRepo: the local values hold" '[ "$(setting owner.name)" = "Local Person" ] && [ "$(setting limits.maxWorkers)" = 5 ]'
check "no setupRepo: no needs-you item, the setup-repo item settled" '[ -z "$(items)" ] && grep -q "profile:setup-repo:" "$T/p.json"'

# 2. Prod copy present (origin/prod): the repo's profile is used.
local_profile "$(entry example-person/example-kit "$R")"
show
check "prod copy: source is the setup repo" '[ "$(f source.kind)" = setup-repo ] && [ "$(f source.repo)" = example-person/example-kit ]'
check "prod copy: read from origin/prod" '[ "$(f source.ref)" = refs/remotes/origin/prod ]'
check "prod copy: the repo's values are used, not the local ones" '[ "$(setting owner.name)" = "Practice Person" ] && [ "$(setting limits.maxWorkers)" = 2 ]'
check "prod copy: a setting the repo leaves out keeps its default" '[ "$(setting limits.homeStart)" = 85 ]'
check "prod copy: no needs-you item" '[ -z "$(items)" ]'
check "prod copy: get reads it too" '[ "$(get owner.name)" = "Practice Person" ]'
check "prod copy: nothing listed as ignored" '[ "$(f ignored)" = "[]" ]'

# 3. Only what is on prod counts: a change on main or in the working tree is not used.
printf '{"owner": {"name": "Unreleased Person"}}\n' > "$R/profile.json"
g "$R" commit -q -am "Change the profile on main"
printf '{"owner": {"name": "Working Tree Person"}}\n' > "$R/profile.json"
show
check "unreleased change: prod's value still holds" '[ "$(setting owner.name)" = "Practice Person" ]'
g "$R" checkout -q -- profile.json

# 4. A local prod branch with no origin/prod is the fallback ref.
g "$R" update-ref -d refs/remotes/origin/prod
g "$R" branch -q prod HEAD~1
show
check "local prod: read from refs/heads/prod" '[ "$(f source.ref)" = refs/heads/prod ] && [ "$(setting owner.name)" = "Practice Person" ]'

# 5. Prod copy absent: no prod yet, or no clone on this Mac. The local profile holds, silently.
g "$R" branch -q -D prod
show
check "no prod yet: source is local" '[ "$(f source.kind)" = local ]'
check "no prod yet: the local values hold" '[ "$(setting owner.name)" = "Local Person" ]'
check "no prod yet: no needs-you item" '[ -z "$(items)" ]'
check "no prod yet: setupRepo in the local profile is not listed as ignored" '[ "$(f ignored)" = "[]" ]'
local_profile "$(entry example-person/example-kit "$T/no-such-clone")"
show
check "no clone: the local values hold, no item" '[ "$(f source.kind)" = local ] && [ "$(setting owner.name)" = "Local Person" ] && [ -z "$(items)" ]'

# 6. Prod copy malformed: the local profile holds and one item says so.
local_profile "$(entry example-person/example-kit "$R")"
printf '{"owner": {"name": "Broken"' > "$R/profile.json"
g "$R" commit -q -am "Break the profile"
g "$R" update-ref refs/remotes/origin/prod "$(g "$R" rev-parse HEAD)"
show
check "malformed: source is local" '[ "$(f source.kind)" = local ]'
check "malformed: the local values hold" '[ "$(setting owner.name)" = "Local Person" ]'
check "malformed: one setup-repo needs-you item" '[ "$(items)" = profile:setup-repo ]'
check "malformed: the item says it is not valid JSON" 'grep -q "not valid JSON" "$T/p.json"'
printf '["a list"]\n' > "$R/profile.json"
g "$R" commit -q -am "A list, not an object"
g "$R" update-ref refs/remotes/origin/prod "$(g "$R" rev-parse HEAD)"
show
check "a JSON list on prod: local holds, one item" '[ "$(setting owner.name)" = "Local Person" ] && [ "$(items)" = profile:setup-repo ]'

# 7. Prod values outside the kit's limits are refused like local ones.
printf '{"owner": {"name": "Practice Person"}, "limits": {"homeStart": 99}}\n' > "$R/profile.json"
g "$R" commit -q -am "Out of limits"
g "$R" update-ref refs/remotes/origin/prod "$(g "$R" rev-parse HEAD)"
show
check "out of limits on prod: refused, default used, one refused item" '[ "$(f source.kind)" = setup-repo ] && [ "$(setting limits.homeStart)" = 85 ] && [ "$(items)" = profile:refused ]'

# 8. A clone of another repo (the kit's own, say) is never read.
local_profile "$(entry example-person/other-name "$R")"
show
check "wrong origin: local holds, one item naming the repo" '[ "$(f source.kind)" = local ] && [ "$(setting owner.name)" = "Local Person" ] && [ "$(items)" = profile:setup-repo ] && grep -q "not a clone of example-person/other-name" "$T/p.json"'

# 9. A bad setupRepo entry.
local_profile "$(entry example-person/example-kit relative/folder)"
show
check "relative path: local holds, one item" '[ "$(setting owner.name)" = "Local Person" ] && [ "$(items)" = profile:setup-repo ]'
local_profile "$(entry not-a-repo "$R")"
show
check "repo not owner/name: local holds, one item" '[ "$(setting owner.name)" = "Local Person" ] && [ "$(items)" = profile:setup-repo ]'

# 11. The tracker setting (KIT-199): unset is none, the profile's value, the repo's override.
tracker() { ZEROE_AGENTIC_DIR="$Z" "$PY" -I "$PROFILE" tracker "$@" > "$T/t.json"; }
tf() { "$PY" -I -c 'import json,sys; v=json.load(open(sys.argv[1]))[sys.argv[2]]; print("null" if v is None else v)' "$T/t.json" "$1"; }
P="$T/project"
mkdir -p "$P/.ledger"
printf '{"owner": {"name": "Local Person"}}\n' > "$Z/profile.json"
tracker
check "tracker unset: none, from the default" '[ "$(tf kind)" = none ] && [ "$(tf source)" = default ]'
tracker "$P"
check "tracker unset, repo with no ledger tracker: none" '[ "$(tf kind)" = none ]'
printf '{"tracker": "linear"}\n' > "$Z/profile.json"
tracker
check "tracker as a string: linear from the profile" '[ "$(tf kind)" = linear ] && [ "$(tf source)" = profile ]'
printf '{"tracker": {"kind": "other", "description": "A shared sheet of requests"}}\n' > "$Z/profile.json"
tracker
check "tracker other with a description" '[ "$(tf kind)" = other ] && [ "$(tf description)" = "A shared sheet of requests" ]'
printf '{"tracker": {"kind": "other"}}\n' > "$Z/profile.json"
show
tracker
check "tracker other without a description: refused, none holds" '[ "$(tf kind)" = none ] && [ "$(items)" = profile:refused ] && grep -q "needs a description" "$T/p.json"'
printf '{"tracker": "trello"}\n' > "$Z/profile.json"
show
check "tracker of an unknown kind: refused" '[ "$(items)" = profile:refused ] && [ "$(setting tracker)" = null ]'
printf '{"tracker": {"kind": "jira", "board": "x"}}\n' > "$Z/profile.json"
show
check "tracker with an unknown key: refused" '[ "$(items)" = profile:refused ]'
printf '{"tracker": "jira"}\n' > "$Z/profile.json"
show
check "tracker is a known section, not listed as ignored" '[ "$(f ignored)" = "[]" ] && [ -z "$(items)" ]'
printf '{"project": "x", "tracker": "github-issues"}\n' > "$P/.ledger/ledger.json"
tracker "$P"
check "repo override wins over the profile" '[ "$(tf kind)" = github-issues ] && [ "$(tf source)" = repo ]'
printf '{"project": "x", "tracker": "none"}\n' > "$P/.ledger/ledger.json"
tracker "$P"
check "repo override none turns intake off for that project" '[ "$(tf kind)" = none ] && [ "$(tf source)" = repo ]'
printf '{"project": "x", "tracker": "asana"}\n' > "$P/.ledger/ledger.json"
tracker "$P"
check "bad repo override: the profile holds and the problem is named" '[ "$(tf kind)" = jira ] && [ "$(tf source)" = profile ] && grep -q "refused" "$T/t.json"'
mv "$P/.ledger/ledger.json" "$T/real-ledger.json"
printf '{"tracker": "linear"}\n' > "$T/real-ledger.json"
ln -s "$T/real-ledger.json" "$P/.ledger/ledger.json"
tracker "$P"
check "symlinked ledger.json: not read, the profile holds" '[ "$(tf kind)" = jira ] && grep -q symlink "$T/t.json"'
rm -f "$P/.ledger/ledger.json"
if ZEROE_AGENTIC_DIR="$Z" "$PY" -I "$PROFILE" tracker "$T/no-such-folder" >/dev/null 2>&1; then bad "tracker on a missing folder exits non-zero"; else ok; fi
local_profile ""

# 12. heartbeat.url (session 151): a secret, so it is read from the local file only, and show and
# get print "set", never the address. The setup repo's copy of it is refused, never used.
HB_UUID="0f1e2d3c-4b5a-4968-8776-a5b4c3d2e1f0"
HB_URL="https://hc-ping.com/$HB_UUID"
hb_url() { ZEROE_AGENTIC_DIR="$Z" "$PY" -I -c 'import importlib.util,sys
s=importlib.util.spec_from_file_location("p", sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
u,p=m.heartbeat_url(); print("none" if u is None else u); print("none" if p is None else p)' "$PROFILE"; }
printf '{"owner": {"name": "Local Person"}, "heartbeat": {"url": "%s"}}\n' "$HB_URL" > "$Z/profile.json"
show
check "heartbeat: show says set, never the address" '[ "$(setting heartbeat.url)" = set ] && ! grep -q "$HB_UUID" "$T/p.json"'
check "heartbeat: get says set" '[ "$(get heartbeat.url)" = set ]'
check "heartbeat: a known key, not ignored, no item" '[ "$(f ignored)" = "[]" ] && [ -z "$(items)" ]'
check "heartbeat: heartbeat_url() gives the address to the ping script" '[ "$(hb_url | head -1)" = "$HB_URL" ]'
printf '{"heartbeat": {"url": "%s/fail", "period": 90}}\n' "$HB_URL" > "$Z/profile.json"
show
check "heartbeat: a signal suffix is refused, the reason never quotes it" '[ "$(setting heartbeat.url)" = null ] && [ "$(items)" = profile:refused ] && ! grep -q "$HB_UUID" "$T/p.json"'
check "heartbeat: an unknown heartbeat key is listed as ignored" '[ "$(f ignored)" = "[\"heartbeat.period\"]" ]'
check "heartbeat: heartbeat_url() refuses it too" '[ "$(hb_url | head -1)" = none ] && hb_url | tail -1 | grep -q "Healthchecks.io ping address"'
printf '{"heartbeat": {}}\n' > "$Z/profile.json"
check "heartbeat: unset gives no address and no problem" '[ "$(hb_url | tr "\n" " ")" = "none none " ]'
# The setup repo's prod copy holds an address: refused there; the local file's own one still holds.
printf '{"owner": {"name": "Practice Person"}, "heartbeat": {"url": "https://hc-ping.com/1f1e2d3c-4b5a-4968-8776-a5b4c3d2e1f0"}}\n' > "$R/profile.json"
g "$R" commit -q -am "An address in the repo"
g "$R" update-ref refs/remotes/origin/prod "$(g "$R" rev-parse HEAD)"
local_profile "$(entry example-person/example-kit "$R"), \"heartbeat\": {\"url\": \"$HB_URL\"}"
show
check "heartbeat in the setup repo: the repo's other settings are used" '[ "$(f source.kind)" = setup-repo ] && [ "$(setting owner.name)" = "Practice Person" ]'
check "heartbeat in the setup repo: refused with one item, the local address holds" '[ "$(items)" = profile:refused ] && grep -q "never from the setup repo" "$T/p.json" && [ "$(setting heartbeat.url)" = set ] && [ "$(hb_url | head -1)" = "$HB_URL" ]'
check "heartbeat in the setup repo: neither address is printed" '! grep -q "e2d3c-4b5a" "$T/p.json"'
local_profile "$(entry example-person/example-kit "$R")"
show
check "heartbeat only in the setup repo: refused, not used, no ping address" '[ "$(setting heartbeat.url)" = null ] && [ "$(items)" = profile:refused ] && [ "$(hb_url | head -1)" = none ]'
local_profile ""

# 13. design_library (session 166): where the design system library is, {repo, folder}. Not set is
# the default and prints nothing; a bad repo or folder is refused, so not set holds.
get_rc() { ZEROE_AGENTIC_DIR="$Z" "$PY" -I "$PROFILE" get design_library > "$T/dl.out" 2> "$T/dl.err"; echo $?; }
dl() { "$PY" -I -c 'import json,sys; v=json.load(open(sys.argv[1])); print(v[sys.argv[2]])' "$T/dl.out" "$1"; }
printf '{"owner": {"name": "Local Person"}}\n' > "$Z/profile.json"
show
check "design_library not set: get exits 0 and prints nothing" '[ "$(get_rc)" = 0 ] && [ ! -s "$T/dl.out" ] && [ ! -s "$T/dl.err" ]'
check "design_library not set: null in show, no needs-you item" '[ "$(setting design_library)" = null ] && [ -z "$(items)" ]'
printf '{"design_library": {"repo": "example-org/example-designs", "folder": "/srv/example-designs"}}\n' > "$Z/profile.json"
show
check "design_library set and good: get exits 0 and prints the value as one line of JSON" '[ "$(get_rc)" = 0 ] && [ "$(wc -l < "$T/dl.out" | tr -d " ")" = 1 ] && [ "$(dl repo)" = example-org/example-designs ] && [ "$(dl folder)" = /srv/example-designs ]'
check "design_library set and good: a known key, not ignored, no item" '[ "$(f ignored)" = "[]" ] && [ -z "$(items)" ]'
printf '{"design_library": {"repo": "example-designs", "folder": "/srv/example-designs"}}\n' > "$Z/profile.json"
show
check "design_library bad repo: refused with one item, not set holds" '[ "$(setting design_library)" = null ] && [ "$(items)" = profile:refused ] && grep -q "design_library.repo must be owner/name" "$T/p.json"'
check "design_library bad repo: get prints nothing" '[ "$(get_rc)" = 0 ] && [ ! -s "$T/dl.out" ]'
printf '{"design_library": {"repo": "example-org/example-designs", "folder": "designs"}}\n' > "$Z/profile.json"
show
check "design_library bad folder: refused with one item, not set holds" '[ "$(setting design_library)" = null ] && [ "$(items)" = profile:refused ] && grep -q "design_library.folder must be an absolute folder" "$T/p.json"'
check "design_library bad folder: get prints nothing" '[ "$(get_rc)" = 0 ] && [ ! -s "$T/dl.out" ]'
printf '{"design_library": {"repo": "example-org/example-designs"}}\n' > "$Z/profile.json"
show
check "design_library without a folder: refused" '[ "$(setting design_library)" = null ] && [ "$(items)" = profile:refused ]'
printf '{"design_library": {"repo": "example-org/example-designs", "folder": "/srv/example-designs", "branch": "main"}}\n' > "$Z/profile.json"
show
check "design_library with an unknown key: refused" '[ "$(setting design_library)" = null ] && grep -q "knows only repo and folder" "$T/p.json"'
printf '{"design_library": "example-org/example-designs"}\n' > "$Z/profile.json"
show
check "design_library as a string: refused" '[ "$(setting design_library)" = null ] && [ "$(items)" = profile:refused ]'
local_profile ""

# 14. trustedBots (decision 110): the bots the owner trusts. Unset is an empty list; a bad entry
# refuses the whole list, so the empty default holds; a repeated name counts once.
printf '{"owner": {"name": "Local Person"}}\n' > "$Z/profile.json"
show
check "trustedBots unset: get prints [], show has [], no item" '[ "$(get trustedBots)" = "[]" ] && [ "$(f settings.trustedBots)" = "[]" ] && [ -z "$(items)" ]'
printf '{"trustedBots": ["example-bot", "second.bot_2", "example-bot"]}\n' > "$Z/profile.json"
show
check "trustedBots set: the names, a repeat once, a known key, no item" '[ "$(get trustedBots)" = "[\"example-bot\", \"second.bot_2\"]" ] && [ "$(f ignored)" = "[]" ] && [ -z "$(items)" ]'
printf '{"trustedBots": []}\n' > "$Z/profile.json"
show
check "trustedBots empty: allowed, no item" '[ "$(get trustedBots)" = "[]" ] && [ -z "$(items)" ]'
printf '{"trustedBots": ["example-bot", "bad bot"]}\n' > "$Z/profile.json"
show
check "trustedBots with a name holding a space: the whole list refused, [] holds" '[ "$(get trustedBots)" = "[]" ] && [ "$(items)" = profile:refused ] && grep -q "trustedBots\[1\] must be a bot name" "$T/p.json"'
printf '{"trustedBots": "example-bot"}\n' > "$Z/profile.json"
show
check "trustedBots as a string: refused" '[ "$(get trustedBots)" = "[]" ] && [ "$(items)" = profile:refused ]'
printf '{"trustedBots": ["-x"]}\n' > "$Z/profile.json"
show
check "trustedBots name starting with -: refused" '[ "$(get trustedBots)" = "[]" ] && [ "$(items)" = profile:refused ]'
"$PY" -I -c 'import json; print(json.dumps({"trustedBots": ["b%d" % i for i in range(21)]}))' > "$Z/profile.json"
show
check "trustedBots with 21 names: refused" '[ "$(get trustedBots)" = "[]" ] && grep -q "at most 20 bot names" "$T/p.json"'
# Session 184: trustedBots is read from the local file only, never from the setup repo's prod copy.
printf '{"owner": {"name": "Practice Person"}, "trustedBots": ["repo-bot"]}\n' > "$R/profile.json"
g "$R" commit -q -am "A trusted bot in the repo"
g "$R" update-ref refs/remotes/origin/prod "$(g "$R" rev-parse HEAD)"
local_profile "$(entry example-person/example-kit "$R"), \"trustedBots\": [\"local-bot\"]"
show
check "trustedBots in the setup repo: the repo's other settings are used" '[ "$(f source.kind)" = setup-repo ] && [ "$(setting owner.name)" = "Practice Person" ]'
check "trustedBots in the setup repo: refused with one item, the local list holds" '[ "$(get trustedBots)" = "[\"local-bot\"]" ] && [ "$(f settings.trustedBots)" = "[\"local-bot\"]" ] && [ "$(items)" = profile:refused ] && grep -q "trustedBots is read from this Mac" "$T/p.json"'
local_profile "$(entry example-person/example-kit "$R")"
show
check "trustedBots only in the setup repo: refused, not used, [] holds" '[ "$(get trustedBots)" = "[]" ] && [ "$(items)" = profile:refused ]'
local_profile ""

# 10. Read-only: the clone and the kit's folder are as the test left them.
check "read-only: the clone's working tree is clean" '[ -z "$(g "$R" status --porcelain)" ]'
check "read-only: the kit's folder holds only the test's profile" '[ "$(cd "$Z" && find . -type f)" = "./profile.json" ]'

echo "profile setup repo: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
