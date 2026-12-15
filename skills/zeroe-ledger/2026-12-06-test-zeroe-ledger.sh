#!/bin/bash
# Test for the Zeroe Ledger helper script (session numbers and the counter, decision 34).
# Prints one line per check:  OK|WRONG | check
# Exits 1 if any check is wrong. Run it from anywhere:
#   skills/zeroe-ledger/2026-12-06-test-zeroe-ledger.sh
#
# Everything happens in one mktemp folder, deleted at the end: a bare repository standing in
# for GitHub, two clones of it, and a ZEROE_AGENTIC_DIR of its own. No network, no Orca,
# no GitHub. Git runs with no global or system config, so this Mac's hooks and settings
# are not used.

HERE=$(cd "$(dirname "$0")" && pwd -P)
SCRIPT="$HERE/2026-12-06-zeroe-ledger.py"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-ledger-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}

umask 022   # the usual umask, so the repo's files start at 644 as a checkout makes them
export HOME="$TMP/home"
export ZEROE_AGENTIC_DIR="$TMP/zeroe"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Example GIT_AUTHOR_EMAIL=example@example.invalid
export GIT_COMMITTER_NAME=Example GIT_COMMITTER_EMAIL=example@example.invalid
mkdir -p "$HOME"

zl() { python3 -I "$SCRIPT" "$@"; }
g() { git -c init.defaultBranch=main -c core.hooksPath=/dev/null "$@"; }

# The imported kit starts with an empty journal and a closed archive.
(
  set -e
  g init -q "$TMP/import"
  cd "$TMP/import"
  export ZEROE_AGENTIC_DIR="$TMP/kit-state"
  mkdir -p .ledger docs
  printf '%s\n' '{"prefix":"KIT","slug":"zeroe-agentic","session":223,"zeroeLedger":{"since":223,"reconciled":{}},"adopted":{"decisions":"docs/decisions.md"}}' > .ledger/ledger.json
  printf '| # | Decision |\n|---|---|\n| 119 | Standards |\n' > docs/decisions.md
  printf 'KIT-656 OQ-830 V-55 BUG-39\n' > KIT_OPEN_ITEMS.md
  g add -A
  g commit -qm import
  zl list --offline > "$TMP/start"
  grep -qx 'merged, not reconciled: none' "$TMP/start"
  for id in KIT-657 OQ-831 V-56 VAR-1 BUG-40; do
    zl next-id "${id%-*}" --offline > "$TMP/item"
    grep -qx "next: $id" "$TMP/item"
  done
  for n in 222 223; do
    zl check-branch --branch session-$n-kit13-old > "$TMP/closed" 2>&1 && exit 1
    grep -q "archive through 223" "$TMP/closed"
  done
  zl reserve KIT-13 new --offline > "$TMP/first"
  grep -qx 'session: 224' "$TMP/first"
  grep -qx 'branch: session-224-kit13-new' "$TMP/first"
  zl reserve-decision 224 > "$TMP/decision"
  grep -qx 'decision: 120' "$TMP/decision"
  g checkout -qb session-224-kit13-new
  ZEROE_AGENTIC_DIR="$TMP/other-mac" zl check-branch > "$TMP/other-branch"
  grep -qx 'session: 224' "$TMP/other-branch"
  test ! -e "$TMP/other-mac/ledger"
  mkdir docs/briefs
  touch docs/briefs/BRIEF-session-224-new.md docs/briefs/SESSION-224-close-out.md
  g add docs/briefs
  g commit -qm task
  g checkout -q main
  g merge -q --no-ff session-224-kit13-new -m first
  zl list --offline > "$TMP/merged"
  grep -qx 'merged, not reconciled: 224' "$TMP/merged"
  zl check-branch --branch session-224-kit13-clash > "$TMP/clash" 2>&1 && exit 1
  grep -q 'already used on refs/heads/main' "$TMP/clash"
  g checkout -qb ledger-reconcile-224
  zl reconcile 224 "$(g rev-parse main)"
  g update-ref refs/remotes/origin/main refs/heads/main
  g checkout -q main
  printf '%s\n' '{"prefix":"DEMO","slug":"demo","session":230,"zeroeLedger":{"since":223,"reconciled":{}}}' > .ledger/ledger.json
  g commit -qam ordinary
  zl check-branch --branch session-220-ex3-open > "$TMP/remote-floor" 2>&1 && exit 1
  grep -q 'archive through 223' "$TMP/remote-floor"
  g update-ref -d refs/remotes/origin/main
  zl check-branch --branch session-220-ex3-open
) > "$TMP/boundary.log" 2>&1
boundary_rc=$?
check "kit import, cross-Mac branch, counters, first merge and both main refs" test "$boundary_rc" -eq 0
[ "$boundary_rc" -eq 0 ] || cat "$TMP/boundary.log"

ORIGIN="$TMP/github/example/demo.git"
WORK="$TMP/work"
OTHER="$TMP/other"
mkdir -p "$TMP/github/example"
g init -q --bare "$ORIGIN"
g init -q "$WORK"
cd "$WORK" || exit 1
mkdir -p .ledger docs/briefs
cat > .ledger/ledger.json <<'__FIXTURE_END__'
{
  "project": "Demo",
  "prefix": "DEMO",
  "slug": "demo",
  "tier": "full",
  "session": 3,
  "statusVocab": ["Live", "Current", "Planned"],
  "digest": { "defaultWindow": "last 7 days" },
  "mirror": { "adapter": "none" }
}
__FIXTURE_END__
for n in 01 02 03; do
  printf '# BRIEF %s\n' "$n" > "docs/briefs/BRIEF-session-$n-goal-$n.md"
  printf '# SESSION %s\n' "$n" > "docs/briefs/SESSION-$n-close-out.md"
done
g add -A && g commit -qm "Seed the ledger"
SEED=$(g rev-parse HEAD)
g remote add origin "$ORIGIN"
g push -q origin main
g branch session-04-ex4-local-only           # a local branch, never pushed

# Another Mac pushes session 05; this clone has not fetched it.
g clone -q "$ORIGIN" "$OTHER"
( cd "$OTHER" && g checkout -q -b session-05-ex5-elsewhere && g commit -q --allow-empty -m "Other Mac" \
  && g push -q origin session-05-ex5-elsewhere )

# ================= reserve: numbers in use
out=$(zl next EX-6 first-task)
check "next skips the remote branch nobody fetched (05), and the local 04" grep -q '^session: 06$' <<<"$out"
check "next records nothing" test ! -e "$ZEROE_AGENTIC_DIR/ledger/example-demo.json"

snapshot() { find "$WORK" -type f -print0 | sort -z | xargs -0 shasum; }
before=$(snapshot)
out=$(zl reserve EX-6 "First Task")
after=$(snapshot)
check "reserve gives 06" grep -q '^session: 06$' <<<"$out"
check "reserve names the branch session-06-ex6-first-task" grep -q '^branch: session-06-ex6-first-task$' <<<"$out"
check "reserve changes no file in the repo, .git included" test "$before" = "$after"
check "reserve records under ZEROE_AGENTIC_DIR, keyed by owner and name" \
  python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["reservations"][0]["session"]==6' \
  "$ZEROE_AGENTIC_DIR/ledger/example-demo.json"
check "nothing written under the default ~/.zeroe-agentic" test ! -e "$HOME/.zeroe-agentic"
mode_is() { python3 -I -c 'import os,sys; sys.exit(0 if os.stat(sys.argv[1]).st_mode & 0o777 == int(sys.argv[2], 8) else 1)' "$1" "$2"; }
check "the folder is created private, mode 700, as the session register makes it" mode_is "$ZEROE_AGENTIC_DIR" 700
check "and its ledger/ folder, mode 700" mode_is "$ZEROE_AGENTIC_DIR/ledger" 700
check "and the reservations file is private, mode 600" mode_is "$ZEROE_AGENTIC_DIR/ledger/example-demo.json" 600
check "no temporary file is left behind" test -z "$(find "$ZEROE_AGENTIC_DIR" -name '.tmp-*')"

out2=$(zl reserve EX-7 second-task)
check "a second reserve, one after the other, gets 07" grep -q '^session: 07$' <<<"$out2"
check "and its own branch name" grep -q '^branch: session-07-ex7-second-task$' <<<"$out2"

# ================= two reservations at once
for i in 1 2 3 4 5 6; do zl reserve "EX-$((20 + i))" "parallel-$i" > "$TMP/par-$i.out" 2>&1 & done
wait
nums=$(grep -h '^session:' "$TMP"/par-*.out | sort)
check "six reservations at once all succeed" test "$(grep -c '^session:' <<<"$nums")" = 6
check "six reservations at once get six different numbers" test "$(sort -u <<<"$nums" | wc -l | tr -d ' ')" = 6
check "and they are 08 to 13" test "$(tr '\n' ' ' <<<"$nums")" = "session: 08 session: 09 session: 10 session: 11 session: 12 session: 13 "

# ================= input checks
check "a slug with shell characters is refused" bash -c '! python3 -I "$0" next EX-1 "a;b" ' "$SCRIPT"
check "an item with a slash is refused" bash -c '! python3 -I "$0" next "EX/1" ok' "$SCRIPT"
err=$(zl next EX-1 x --remote=--upload-pack=touch 2>&1 >/dev/null)
check "a remote that looks like an option is refused" grep -q 'REFUSED: the remote must be a plain remote name' <<<"$err"
err=$(zl next EX-1 x --remote='origin;x' 2>&1 >/dev/null)
check "a remote with shell characters is refused" grep -q 'REFUSED: the remote must be' <<<"$err"
err=$(zl next EX-1 x --main=--orphan 2>&1 >/dev/null)
check "a main branch that looks like an option is refused" grep -q 'REFUSED: the main branch must be' <<<"$err"

# ================= an unreachable remote
g remote set-url origin "$TMP/github/example/missing.git"
check "reserve refuses when the remote cannot be read" bash -c '! python3 -I "$0" next EX-1 x' "$SCRIPT"
err=$(zl next EX-1 x 2>&1 >/dev/null)
check "and says how to go on (--offline)" grep -q -- '--offline' <<<"$err"
out=$(zl next EX-1 x --offline --repo-key example-demo)
check "--offline still counts the reservations (next is 14)" grep -q '^session: 14$' <<<"$out"
g remote set-url origin "$ORIGIN"

# ================= the repo's own config cannot make ls-remote run a command
# remote.<name>.uploadpack is run through a shell for a local remote such as this one.
g config remote.origin.uploadpack "touch '$TMP/planted-uploadpack-ran'; git-upload-pack"
out=$(zl next EX-1 x)
check "a planted remote.origin.uploadpack does not run" test ! -e "$TMP/planted-uploadpack-ran"
check "and next still reads the remote (14)" grep -q '^session: 14$' <<<"$out"
g config --unset remote.origin.uploadpack
# core.sshCommand: a stand-in ssh first on PATH answers instead of a network, and fails.
mkdir -p "$TMP/sshstub"
printf '#!/bin/bash\ntouch "%s"\nexit 1\n' "$TMP/plain-ssh-ran" > "$TMP/sshstub/ssh"
chmod +x "$TMP/sshstub/ssh"
g remote add viassh "ssh://example.invalid/demo.git"
g config core.sshCommand "touch '$TMP/planted-sshcommand-ran'; false"
err=$(env -u GIT_SSH -u GIT_SSH_COMMAND PATH="$TMP/sshstub:$PATH" \
  python3 -I "$SCRIPT" next EX-1 x --remote viassh 2>&1 >/dev/null)
check "a planted core.sshCommand does not run" test ! -e "$TMP/planted-sshcommand-ran"
check "plain ssh runs instead (the stand-in), and its failure is a refusal" \
  bash -c 'test -e "$1" && grep -q "REFUSED: could not reach the remote" <<<"$2"' _ "$TMP/plain-ssh-ran" "$err"
g config --unset core.sshCommand
g remote remove viassh
# An ext:: remote runs its command when the repo allows ext (decided by the coordinator, 6 Dec).
g remote add viaext "ext::sh -c touch% $TMP/planted-ext-ran"
g config protocol.ext.allow always
err=$(zl next EX-1 x --remote viaext 2>&1 >/dev/null)
check "a planted ext:: remote does not run, even with protocol.ext.allow=always" test ! -e "$TMP/planted-ext-ran"
check "and it is a refusal: a name:: URL is not one the script reaches" \
  grep -q "REFUSED: the URL of the remote 'viaext' is not one this script will reach: it names a remote helper" <<<"$err"
g config --unset protocol.ext.allow
g remote remove viaext
# A git:// remote runs core.gitProxy in place of a connection, so no network is reached.
g remote add viagit "git://example.invalid/demo.git"
g config core.gitProxy "$TMP/planted-gitproxy"
printf '#!/bin/bash\ntouch "%s"\nexit 1\n' "$TMP/planted-gitproxy-ran" > "$TMP/planted-gitproxy"
chmod +x "$TMP/planted-gitproxy"
err=$(zl next EX-1 x --remote viagit 2>&1 >/dev/null)
check "a planted core.gitProxy on a git:// remote does not run" test ! -e "$TMP/planted-gitproxy-ran"
check "and it is a refusal: git:// is not on the list" \
  grep -q "REFUSED: the URL of the remote 'viagit' is not one this script will reach: it is not an https://" <<<"$err"
g config --unset core.gitProxy
g remote remove viagit
# A URL that starts with "-" would be read as an option. It is refused before git sees it.
g config remote.viadash.url "--upload-pack=touch $TMP/planted-dash-ran"
err=$(zl next EX-1 x --remote viadash 2>&1 >/dev/null)
check "a remote URL starting with - is refused" \
  grep -q "REFUSED: the URL of the remote 'viadash' is not one this script will reach: it starts with -" <<<"$err"
check "and nothing in it ran" test ! -e "$TMP/planted-dash-ran"
g config --remove-section remote.viadash
# Any name:: URL calls a remote helper. A stand-in helper on PATH shows whether it is called.
mkdir -p "$TMP/helperstub"
printf '#!/bin/bash\ntouch "%s"\nexit 1\n' "$TMP/planted-helper-ran" > "$TMP/helperstub/git-remote-zlplanted"
chmod +x "$TMP/helperstub/git-remote-zlplanted"
g config remote.viahelper.url "zlplanted::example"
err=$(PATH="$TMP/helperstub:$PATH" zl next EX-1 x --remote viahelper 2>&1 >/dev/null)
check "a name:: remote URL is refused" \
  grep -q "REFUSED: the URL of the remote 'viahelper' is not one this script will reach: it names a remote helper" <<<"$err"
check "and its remote helper is not called" test ! -e "$TMP/planted-helper-ran"
check "and the refusal does not print the URL (it may hold a token)" bash -c '! grep -q example <<<"$1"' _ "$err"
g config --remove-section remote.viahelper
# url.<base>.insteadOf in the repo's config would send the call somewhere else: here, to a
# decoy remote that holds a session-40 branch. The call must still read the real remote.
DECOY="$TMP/github/example/decoy.git"
g init -q --bare "$DECOY"
g push -q "$DECOY" "$SEED:refs/heads/session-40-ex40-decoy"
g config "url.$DECOY.insteadOf" "$ORIGIN"
out=$(zl next EX-1 x)
check "a planted url.<base>.insteadOf does not redirect the call (next is 14, not 41)" grep -q '^session: 14$' <<<"$out"
g config --remove-section "url.$DECOY"

# ================= https: the repo's core.askPass never runs; this Mac's sign-in helper does
# A local https server stands in for GitHub: a self-signed certificate, made here, and a
# password. It answers 401 without the password, and serves the bare repo's branches with
# it. No network: it listens on 127.0.0.1 only.
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=127.0.0.1 \
  -keyout "$TMP/https.key" -out "$TMP/https.crt" >/dev/null 2>&1
HTTPS_SERVER='
import base64, http.server, os, ssl, subprocess, sys
repo, cert, key, portfile = sys.argv[1:5]
want = "Basic " + base64.b64encode(b"example:letmein").decode()
env = {k: v for k, v in os.environ.items() if k != "GIT_PROTOCOL"}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass
    def reply(self, code, body=b"", kind="text/plain", extra=()):
        self.send_response(code)
        for k, v in extra:
            self.send_header(k, v)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def do_GET(self):
        if self.headers.get("Authorization") != want:
            return self.reply(401, extra=[("WWW-Authenticate", "Basic realm=\"demo\"")])
        if not self.path.endswith("/info/refs?service=git-upload-pack"):
            return self.reply(404)
        refs = subprocess.run(["git", "upload-pack", "--stateless-rpc", "--advertise-refs", repo],
                              capture_output=True, env=env).stdout
        self.reply(200, b"001e# service=git-upload-pack\n0000" + refs,
                   "application/x-git-upload-pack-advertisement")
srv = http.server.HTTPServer(("127.0.0.1", 0), H)
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(cert, key)
srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
with open(portfile + ".tmp", "w") as f:
    f.write(str(srv.server_address[1]))
os.rename(portfile + ".tmp", portfile)
srv.serve_forever()
'
python3 -I -c "$HTTPS_SERVER" "$ORIGIN" "$TMP/https.crt" "$TMP/https.key" "$TMP/https.port" 2>/dev/null &
HTTPS_PID=$!
disown "$HTTPS_PID" 2>/dev/null   # no "Terminated" line when the trap stops it
trap 'kill "$HTTPS_PID" 2>/dev/null; rm -rf "$TMP"' EXIT
for _ in $(seq 50); do [ -s "$TMP/https.port" ] && break; sleep 0.1; done
check "the stand-in https server started" test -s "$TMP/https.port"
HTTPS_URL="https://127.0.0.1:$(cat "$TMP/https.port" 2>/dev/null)/example/demo.git"
g remote add viahttps "$HTTPS_URL"
# This Mac's own settings stand in a GIT_CONFIG_GLOBAL file: trust the test certificate.
printf '[http]\n\tsslVerify = false\n' > "$TMP/global-no-helper"
# A planted core.askPass in the repo. With no sign-in helper, git would ask it for the password.
printf '#!/bin/bash\ntouch "%s"\nexit 1\n' "$TMP/planted-askpass-ran" > "$TMP/planted-askpass"
chmod +x "$TMP/planted-askpass"
g config core.askPass "$TMP/planted-askpass"
err=$(env -u GIT_ASKPASS -u SSH_ASKPASS GIT_CONFIG_GLOBAL="$TMP/global-no-helper" \
  python3 -I "$SCRIPT" next EX-1 x --remote viahttps --repo-key example-demo 2>&1 >/dev/null)
check "a planted core.askPass does not run" test ! -e "$TMP/planted-askpass-ran"
check "and with no password the call is a refusal" grep -q "REFUSED: could not reach the remote 'viahttps'" <<<"$err"
# A sign-in helper set outside the repo, as this Mac's keychain helper is: a stub that
# gives the password. The repo's core.askPass is still planted.
printf '#!/bin/bash\ncat >/dev/null\ntouch "%s"\nif [ "$1" = get ]; then echo username=example; echo password=letmein; fi\n' \
  "$TMP/global-helper-ran" > "$TMP/global-helper"
chmod +x "$TMP/global-helper"
# Git passes the helper to a shell. Keep a checkout name with spaces as one path.
cp "$TMP/global-no-helper" "$TMP/global-with-helper"
export LEDGER_TEST_HELPER="$TMP/global-helper"
git config --file "$TMP/global-with-helper" credential.helper '!"$LEDGER_TEST_HELPER"'
out=$(env -u GIT_ASKPASS -u SSH_ASKPASS GIT_CONFIG_GLOBAL="$TMP/global-with-helper" \
  python3 -I "$SCRIPT" next EX-1 x --remote viahttps --repo-key example-demo 2>/dev/null)
check "a sign-in helper set outside the repo is still used" test -e "$TMP/global-helper-ran"
check "so a private https remote still works (next is 14)" grep -q '^session: 14$' <<<"$out"
check "and the planted core.askPass still did not run" test ! -e "$TMP/planted-askpass-ran"
g config --unset core.askPass
g remote remove viahttps

# ================= the worker's check
check "check-branch refuses a branch with no number" bash -c '! python3 -I "$0" check-branch --branch example-dev/some-task' "$SCRIPT"
err=$(zl check-branch --branch example-dev/some-task 2>&1 >/dev/null)
check "and says the coordinator names the branch" grep -q 'reserve' <<<"$err"
check "check-branch refuses main" bash -c '! python3 -I "$0" check-branch --branch main' "$SCRIPT"
check "check-branch refuses a number main already has (02)" bash -c '! python3 -I "$0" check-branch --branch session-02-ex9-clash' "$SCRIPT"
g checkout -q -b session-06-ex6-first-task
out=$(zl check-branch)
check "check-branch reads 06 from the current branch" grep -q '^session: 06$' <<<"$out"
check "and names the brief file" grep -q '^brief: docs/briefs/BRIEF-session-06-first-task.md$' <<<"$out"

# ================= the worker's files, merged with a merge commit
printf '# BRIEF 06\n' > docs/briefs/BRIEF-session-06-first-task.md
printf '# SESSION 06\n' > docs/briefs/SESSION-06-close-out.md
g add docs/briefs && g commit -qm "Open and close session 06"
g checkout -q main
g merge -q --no-ff -m "Merge session 06: EX-6, first task (#11)" session-06-ex6-first-task
M06=$(g rev-parse HEAD)
g checkout -q -b session-08-ex21-parallel-1
printf '# BRIEF 08\n' > docs/briefs/BRIEF-session-08-parallel-1.md
printf '# SESSION 08\n\n**Disposition:** **DONE.**\n\n**PR:** #12 — "Parallel one"\n**Effort:** not measured\n' \
  > docs/briefs/SESSION-08-close-out.md
g add docs/briefs && g commit -qm "Open and close session 08"
g checkout -q main
# Decision 28's subject names no pull request: the number comes from the close-out's PR: line.
g merge -q --no-ff -m "Merge session 08: EX-21, parallel" session-08-ex21-parallel-1
M08=$(g rev-parse HEAD)
# Session 09's branch was made before 06 and 08 merged. It takes main in ("Take main"), then
# merges. "Take main" holds 06's close-out, which its first parent lacks (it came from main,
# the second parent), but it is a merge into the session branch, not a merge into main.
g checkout -q -b session-09-ex22-parallel-2 "$SEED"
printf 'nine\n' > nine.txt
g add nine.txt && g commit -qm "Work for session 09"
g merge -q --no-ff -m "Take main" main
TAKE_MAIN=$(g rev-parse HEAD)
g checkout -q main
g merge -q --no-ff -m "Merge session 09: EX-22, parallel two" session-09-ex22-parallel-2
g checkout -q -b session-07-ex7-second-task "$SEED"
printf '# SESSION 06 on a branch never merged\n' > docs/briefs/SESSION-06-close-out.md
g add docs/briefs && g commit -qm "Never merged"
UNMERGED=$(g rev-parse HEAD)
g checkout -q main

# ================= reconcile
check "reconcile refuses to write on main" bash -c '! python3 -I "$0" reconcile 6 "$1"' "$SCRIPT" "$M06"
g checkout -q -b ledger-reconcile-06
out=$(zl list --offline)
check "list shows 06 and 08 merged and not reconciled" grep -q '^merged, not reconciled: 06 08$' <<<"$out"
check "reconcile refuses a session the merge does not hold (07)" bash -c '! python3 -I "$0" reconcile 7 "$1"' "$SCRIPT" "$M06"
check "reconcile refuses a commit that is not merged" bash -c '! python3 -I "$0" reconcile 6 "$1"' "$SCRIPT" "$UNMERGED"
check "reconcile refuses a merged commit that holds no close-out for the session" bash -c '! python3 -I "$0" reconcile 6 "$1"' "$SCRIPT" "$SEED"
err=$(zl reconcile 6 "$M08" 2>&1 >/dev/null)
check "reconcile refuses a later merge that only carries the close-out along (08's merge for 06)" \
  grep -q 'REFUSED: .*a later merge' <<<"$err"
check "and nothing was recorded" bash -c '! grep -q zeroeLedger .ledger/ledger.json'
check "the Take main commit holds 06's close-out and its first parent does not (the case to catch)" \
  bash -c 'git cat-file -e "$1:docs/briefs/SESSION-06-close-out.md" && ! git cat-file -e "$1^1:docs/briefs/SESSION-06-close-out.md"' _ "$TAKE_MAIN"
err=$(zl reconcile 6 "$TAKE_MAIN" 2>&1 >/dev/null)
check "reconcile refuses a merge of main into a session branch (Take main) for 06" \
  grep -q "REFUSED: .*is not on main's first-parent line" <<<"$err"
check "and nothing was recorded" bash -c '! grep -q zeroeLedger .ledger/ledger.json'

# Values git could read as options
err=$(zl reconcile 6 -- --output=/tmp/x 2>&1 >/dev/null)
check "a merge that looks like an option is refused" grep -q 'REFUSED: the merge commit must be a commit hash' <<<"$err"
err=$(zl reconcile 6 'HEAD~1' 2>&1 >/dev/null)
check "a merge that is not a hex hash (HEAD~1) is refused" grep -q 'REFUSED: the merge commit must be a commit hash' <<<"$err"

# Writing outside the repo
mv .ledger "$TMP/outside-ledger" && ln -s "$TMP/outside-ledger" .ledger
cp "$TMP/outside-ledger/ledger.json" "$TMP/outside-before.json"
err=$(zl reconcile 6 "$M06" 2>&1 >/dev/null)
check "a symlinked .ledger folder is refused" grep -q 'REFUSED: .ledger is a symlink' <<<"$err"
check "and the file it points to is untouched" cmp -s "$TMP/outside-ledger/ledger.json" "$TMP/outside-before.json"
rm .ledger && mkdir .ledger && ln -s "$TMP/outside-ledger/ledger.json" .ledger/ledger.json
err=$(zl reconcile 6 "$M06" 2>&1 >/dev/null)
check "a symlinked ledger.json is refused" grep -q 'REFUSED: .ledger/ledger.json is a symlink' <<<"$err"
check "and the file it points to is untouched" cmp -s "$TMP/outside-ledger/ledger.json" "$TMP/outside-before.json"
rm -r .ledger && mv "$TMP/outside-ledger" .ledger
check "the repo is back as it was" test -z "$(g status --porcelain)"

# A wrong-typed ledger.json
cp .ledger/ledger.json "$TMP/ledger-good.json"
printf '[1, 2]\n' > .ledger/ledger.json
err=$(zl reconcile 6 "$M06" 2>&1 >/dev/null)
check "a ledger.json that is a list gives a clear error naming the file" \
  grep -q 'REFUSED: .ledger/ledger.json has the wrong shape: it must be a JSON object, not a list' <<<"$err"
check "and no Python traceback" bash -c '! grep -q Traceback <<<"$1"' _ "$err"
printf '{"session": 3, "zeroeLedger": {"since": 3, "reconciled": {"six": "abc1234"}}}\n' > .ledger/ledger.json
err=$(zl reconcile 6 "$M06" 2>&1 >/dev/null)
check "a reconciled key that is not a number gives a clear error naming the file" \
  grep -q "REFUSED: .ledger/ledger.json has the wrong shape: .*'six', which is not a session number" <<<"$err"
cp "$TMP/ledger-good.json" .ledger/ledger.json

cp .ledger/ledger.json "$TMP/ledger-before.json"
out=$(zl reconcile 6 "$M06")
check "reconcile 06 succeeds" grep -q '^counter: 3 -> 6' <<<"$out"
check "reconcile names the pull request from the merge subject" grep -q '^pull request: #11 (from the merge subject)$' <<<"$out"
check "ledger.json keeps its mode (644), not the temporary file's 600" mode_is .ledger/ledger.json 644
check "ledger.json still parses, session 6, 06 reconciled with the merge, since 3" \
  python3 -I -c 'import json,sys; d=json.load(open(".ledger/ledger.json")); z=d["zeroeLedger"]; assert d["session"]==6 and z["reconciled"]=={"06":sys.argv[1]} and z["since"]==3' "$M06"
check "the old fields keep their layout (only two lines change)" \
  test "$(diff "$TMP/ledger-before.json" .ledger/ledger.json | grep -c '^[<>]')" = 3
check "the inline digest block is untouched" grep -q '^  "digest": { "defaultWindow": "last 7 days" },$' .ledger/ledger.json
check "the reservation for 06 is marked reconciled" \
  python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); r=[x for x in d["reservations"] if x["session"]==6][0]; assert r["state"]=="reconciled" and r["merge"]==sys.argv[2]' \
  "$ZEROE_AGENTIC_DIR/ledger/example-demo.json" "$M06"
out=$(zl reconcile 6 "$M06")
check "reconciling 06 again with the same merge changes nothing" grep -q 'unchanged' <<<"$out"
check "reconciling 06 with a different merge is refused" bash -c '! python3 -I "$0" reconcile 6 "$1"' "$SCRIPT" "$M08"
g merge -q --ff-only main 2>/dev/null || g merge -q main -m "Take main"
out=$(zl reconcile 8 "$M08")
check "reconcile 08 raises the counter to 8" grep -q '^counter: 6 -> 8' <<<"$out"
check "the pull request comes from the close-out's PR: line when the subject has none (#12)" \
  grep -q "^pull request: #12 (from the close-out's PR: line)$" <<<"$out"
check "both sessions are recorded" \
  python3 -I -c 'import json; d=json.load(open(".ledger/ledger.json")); assert sorted(d["zeroeLedger"]["reconciled"])==["06","08"]'
g add .ledger/ledger.json && g commit -qm "Reconcile sessions 06 and 08"
g checkout -q main && g merge -q --no-ff -m "Merge ledger-reconcile-06" ledger-reconcile-06
out=$(zl list --offline)
check "after the reconcile merges, nothing waits" grep -q '^merged, not reconciled: none$' <<<"$out"
out=$(zl next EX-30 after-reconcile)
check "the next number is still above every reservation (14)" grep -q '^session: 14$' <<<"$out"

# ================= abandon
out=$(zl abandon 7 --reason "pull request closed without merging")
check "abandon marks 07" grep -q 'abandoned' <<<"$out"
out=$(zl next EX-31 later)
check "an abandoned number is not handed out again" grep -q '^session: 14$' <<<"$out"
check "abandoning a reconciled session is refused" bash -c '! python3 -I "$0" abandon 6' "$SCRIPT"

# ================= next-id: item IDs for the reconcile to mint
cd "$WORK" || exit 1
out=$(zl next-id EX)
check "next-id EX counts reserved items (EX-26 is the highest): EX-27" grep -q '^next: EX-27$' <<<"$out"
printf '# Open items\n### OQ-4 — a question\n### EX-3 — done\nSee VAR-2 and V-1.\n' > DEMO_OPEN_ITEMS.md
g add DEMO_OPEN_ITEMS.md && g commit -qm "Add open items"
out=$(zl next-id OQ)
check "next-id OQ reads the Markdown files: OQ-5" grep -q '^next: OQ-5$' <<<"$out"
out=$(zl next-id V)
check "next-id V is not fooled by VAR-2: V-2" grep -q '^next: V-2$' <<<"$out"
out=$(zl next-id VAR)
check "next-id VAR: VAR-3" grep -q '^next: VAR-3$' <<<"$out"
( cd "$OTHER" && g checkout -q -b session-40-ex40-planned-elsewhere && g push -q origin session-40-ex40-planned-elsewhere )
out=$(zl next-id EX)
check "next-id EX counts an item named only in a remote branch (ex40): EX-41" grep -q '^next: EX-41$' <<<"$out"
check "next-id refuses a kind that is not capital letters" bash -c '! python3 -I "$0" next-id "C;B"' "$SCRIPT"
printf '### EX-60 — an open item in the queue\n' >> DEMO_OPEN_ITEMS.md
g add DEMO_OPEN_ITEMS.md && g commit -qm "Add an open item"
out=$(zl next-id EX)
check "next-id EX still skips a number only a Markdown heading names (EX-60): EX-61" grep -q '^next: EX-61$' <<<"$out"

# ================= reserve refuses an item another session holds (session 28's new-1: KIT-64 twice)
# next-id's lookup, held_only: a reservation that is reserved or merged but not reconciled,
# or a session branch. A Markdown mention never blocks (fix round 1 of PR #113: open items
# are what sessions are reserved for). State here: one of EX-21 to EX-26 holds a live
# reservation for session 13, EX-7's session 07 is abandoned and its local branch is still
# there, session-04-ex4 is a local branch, session-40-ex40 is only on the remote,
# DEMO_OPEN_ITEMS.md has the headings EX-3 and EX-60, and session 06 (EX-6) and 08 are
# reconciled, their local branches still there.
# The six parallel reserves get sessions 08 to 13 in whatever order they win the lock, and
# session 08's reservation is reconciled above whichever item won it. So the live item is
# read from the parallel output (the one that got session 13), never assumed (KIT-102: a
# fixed EX-23 failed whenever EX-23 happened to win session 08).
LIVE_N=$(grep -l '^session: 13$' "$TMP"/par-*.out | sed -E 's/.*par-([0-9])\.out$/\1/')
LIVE="EX-$((20 + LIVE_N))"; LIVE_BARE="EX$((20 + LIVE_N))"; LIVE_LOWER="ex$((20 + LIVE_N))"
check "the item that holds session 13 is one of EX-21 to EX-26 ($LIVE)" grep -qE '^EX-2[1-6]$' <<<"$LIVE"
RES="$ZEROE_AGENTIC_DIR/ledger/example-demo.json"
res_before=$(shasum "$RES")
err=$(zl reserve "$LIVE" again 2>&1 >/dev/null); rc=$?
check "reserve of an item a live reservation holds ($LIVE) is refused, exit 2" test "$rc" = 2
check "with one line naming the reservation" grep -q "^REFUSED: the item $LIVE is already in use: reserved for session 13 (reserved)\. Take a new item from next-id EX, or an open item no other session holds\.\$" <<<"$err"
check "and nothing is recorded" test "$res_before" = "$(shasum "$RES")"
err=$(zl reserve "$LIVE_LOWER" again 2>&1 >/dev/null)
check "the item written without its hyphen ($LIVE_LOWER) is the same item, refused" grep -q "^REFUSED: the item $LIVE_BARE is already in use" <<<"$err"
err=$(zl reserve EX-4 again 2>&1 >/dev/null); rc=$?
check "reserve of an item a local session branch holds (EX-4) is refused" test "$rc" = 2
check "naming the local branch" grep -q 'in use: local branch session-04-ex4-local-only\.' <<<"$err"
err=$(zl reserve EX-40 again 2>&1 >/dev/null); rc=$?
check "reserve of an item only a branch on the remote holds (EX-40) is refused" test "$rc" = 2
check "naming that branch" grep -q 'session-40-ex40-planned-elsewhere' <<<"$err"
( cd "$OTHER" && g checkout -q -b session-41-ex41-fetched main && g push -q origin session-41-ex41-fetched )
g fetch -q origin
err=$(zl reserve EX-41 again --offline 2>&1 >/dev/null); rc=$?
check "reserve --offline of an item an origin/ branch holds (EX-41) is refused" test "$rc" = 2
check "naming origin/session-41-ex41-fetched" grep -q 'in use: branch origin/session-41-ex41-fetched\.' <<<"$err"
err=$(zl reserve EX-6 again 2>&1 >/dev/null); rc=$?
check "reserve of an item a reconciled session's live branch holds (EX-6) is refused" test "$rc" = 2
check "naming the branch, not the reconciled reservation" grep -q 'in use: local branch session-06-ex6-first-task\.' <<<"$err"
check "nothing was recorded by any refusal" test "$res_before" = "$(shasum "$RES")"
res_before=$(shasum "$RES")
err=$(zl next "$LIVE" again 2>&1 >/dev/null); rc=$?
check "next of an item in use ($LIVE) gives the same refusal" test "$rc" = 2
check "word for word" grep -q "^REFUSED: the item $LIVE is already in use: reserved for session 13 (reserved)\. Take a new item from next-id EX, or an open item no other session holds\.\$" <<<"$err"
check "and records nothing" test "$res_before" = "$(shasum "$RES")"
out=$(zl reserve EX-7 second-try)
check "reserve of an item whose only reservation is abandoned (EX-7) is allowed" grep -q '^branch: session-[0-9]*-ex7-second-try$' <<<"$out"
out=$(zl reserve EX-3 open-item-heading 2>&1); rc=$?
check "reserve of an open item with only a ### heading in the Markdown (EX-3) is allowed" test "$rc" = 0
check "and gives its branch" grep -q '^branch: session-[0-9]*-ex3-open-item-heading$' <<<"$out"
out=$(zl next EX-60 queued-item 2>&1); rc=$?
check "next of a queued open item no session holds (EX-60) is allowed" test "$rc" = 0
g branch -q -D session-06-ex6-first-task
out=$(zl reserve EX-6 after-reconcile --offline 2>&1); rc=$?
check "reserve of an item whose reservation is reconciled, its branch gone (EX-6), is allowed" test "$rc" = 0
check "and gives its branch" grep -q '^branch: session-[0-9]*-ex6-after-reconcile$' <<<"$out"
id=$(zl next-id EX | sed -n 's/^next: //p')
out=$(zl reserve "$id" from-next-id)
check "reserve of the item next-id prints ($id) is allowed" grep -q "^item: $id\$" <<<"$out"
out=$(zl next setup no-number)
check "an item with no number is not an ID, so it is not checked" grep -q '^item: SETUP$' <<<"$out"

# ================= decision numbers and minted IDs are reserved like sessions (W0-11, KIT-251)
# A repo of its own and a reservations folder of its own, no remote: the decisions file is
# named by the adopted map, its "Pinned versions"-style table must not count, the plan named
# as the tasks file counts for next-id, and an example ID in another doc does not.
DEC="$TMP/dec"
DZ="$TMP/dec-zeroe"
zd() { ZEROE_AGENTIC_DIR="$DZ" python3 -I "$SCRIPT" "$@"; }
g init -q "$DEC" && cd "$DEC" || exit 1
mkdir -p .ledger docs/briefs plan
printf '{\n  "project": "Dec",\n  "prefix": "KIT",\n  "tier": "full",\n  "session": 0,\n  "adopted": { "tasks": "plan/plan.md", "decisions": "docs/decisions.md" },\n  "mirror": { "adapter": "none" }\n}\n' > .ledger/ledger.json
printf '# Decisions log\n\n| # | Decision | Reason | Date |\n|---|---|---|---|\n| 1 | One | r | d |\n| 2 | Two | r | d |\n| 3 | Three | r | d |\n\n## Pinned versions\n\n| Version | Note |\n|---|---|\n| 50 | a number in another table |\n' > docs/decisions.md
printf '# Open items\n### KIT-3 — an open item\n' > KIT_OPEN_ITEMS.md
printf '# Plan\n### [ ] A task (KIT-30)\n' > plan/plan.md
printf '# A design note\nAn example ID, not a real item: KIT-999.\n' > docs/example.md
g add -A && g commit -qm "A ledger with a decisions log"

err=$(zd reserve-decision 1 2>&1 >/dev/null); rc=$?
check "reserve-decision refuses a task with no session reservation, exit 2" test "$rc" = 2
check "saying it has no reservation of its own" grep -q '^REFUSED: session 01 has no reservation here' <<<"$err"
check "and records nothing" test ! -e "$DZ/ledger/dec.json"
zd reserve KIT-10 task-a >/dev/null
zd reserve KIT-11 task-b >/dev/null
out=$(zd reserve-decision 1)
check "the first task gets decision 4, above the file's highest (3); the other table's 50 does not count" grep -q '^decision: 4$' <<<"$out"
check "and it is recorded" grep -q '^recorded: yes' <<<"$out"
out=$(zd reserve-decision session-02-kit11-task-b)
check "a second task, named by its branch, gets a different number: 5" grep -q '^decision: 5$' <<<"$out"
check "the reservation above the file's highest (4) was skipped" grep -q '^held by live reservations: 4 (session 01)' <<<"$out"
out=$(zd reserve-decision 1)
check "one more for the first task (a new-dec-1) gets 6" grep -q '^decision: 6$' <<<"$out"
err=$(zd reserve-decision session-01-kit99-wrong 2>&1 >/dev/null); rc=$?
check "a branch that is not the session's reserved branch is refused" test "$rc" = 2
check "naming the reserved branch" grep -q 'is reserved for the branch session-01-kit10-task-a' <<<"$err"
check "a task named by something else is refused" bash -c '! ZEROE_AGENTIC_DIR="$1" python3 -I "$0" reserve-decision "1;x"' "$SCRIPT" "$DZ"
zd reserve KIT-12 task-c >/dev/null
out=$(zd reserve-decision 3)
check "a third task gets 7" grep -q '^decision: 7$' <<<"$out"
zd abandon 3 --reason "dropped" >/dev/null
err=$(zd reserve-decision 3 2>&1 >/dev/null); rc=$?
check "an abandoned task holds no reservation of its own: refused" test "$rc" = 2
zd reserve KIT-13 task-d >/dev/null
out=$(zd reserve-decision 4)
check "a released reservation frees its number: the next task gets 7 again" grep -q '^decision: 7$' <<<"$out"
printf '| 9 | Nine, merged | r | d |\n' > "$TMP/row9"
python3 -I -c 'import sys; p, row = sys.argv[1], open(sys.argv[2]).read(); t = open(p).read(); open(p, "w").write(t.replace("| 3 | Three | r | d |\n", "| 3 | Three | r | d |\n" + row))' docs/decisions.md "$TMP/row9"
g add docs/decisions.md && g commit -qm "Decision 9 merged"
out=$(zd reserve-decision 2)
check "a decision merged on main above every reservation (9) is skipped: 10" grep -q '^decision: 10$' <<<"$out"
# The reconcile marks a reservation reconciled; that releases its numbers too.
python3 -I -c 'import json, sys; p = sys.argv[1]; d = json.load(open(p)); [r.update(state="reconciled") for r in d["reservations"] if r["session"] == 2]; json.dump(d, open(p, "w"))' "$DZ/ledger/dec.json"
out=$(zd reserve-decision 1)
check "a reconciled reservation frees its number (10): the next is 10 again" grep -q '^decision: 10$' <<<"$out"
out=$(zd list)
check "list shows each reservation's decisions" grep -q 'session-01-kit10-task-a  decisions 4 6 10$' <<<"$out"
err=$(zd reserve-decision 1 --decisions-file docs/missing.md 2>&1 >/dev/null); rc=$?
check "a decisions file that is not on main is refused" test "$rc" = 2
err=$(zd reserve-decision 1 --decisions-file ../outside.md 2>&1 >/dev/null); rc=$?
check "a decisions file outside the repo is refused" grep -q 'must be a plain path inside the repo' <<<"$err"
printf '{"reservations": [{"session": 1, "decisions": ["7"]}]}\n' > "$TMP/bad-dec.json"
mkdir -p "$TMP/bad-dec/ledger" && cp "$TMP/bad-dec.json" "$TMP/bad-dec/ledger/dec.json"
err=$(ZEROE_AGENTIC_DIR="$TMP/bad-dec" python3 -I "$SCRIPT" reserve-decision 1 2>&1 >/dev/null)
check "decisions that are not whole numbers name the file" grep -q 'has the wrong shape: reservation 1 has "decisions"' <<<"$err"

# Item 6: next-id reads only the Ledger's own files.
out=$(zd next-id KIT)
check "next-id counts the plan the adopted map names and the reservations (KIT-30): KIT-31" grep -q '^next: KIT-31$' <<<"$out"
check "an example ID in a doc that is not a Ledger file (KIT-999) does not move next-id" bash -c '! grep -q "KIT-1000" <<<"$1"' _ "$out"
# Item 3: the reconcile mints against the recorded reservations, and records what it mints.
zd reserve KIT-40 task-e >/dev/null
out=$(zd mint KIT)
check "the reconcile does not mint a reserved KIT ID (KIT-40): it mints KIT-41" grep -q '^minted: KIT-41$' <<<"$out"
check "and records it" grep -q '^recorded: yes' <<<"$out"
out=$(zd next-id KIT)
check "the coordinator's next-id, before the reconcile merges, skips the minted KIT-41: KIT-42" grep -q '^next: KIT-42$' <<<"$out"
check "naming the mint" grep -q '^highest in use: KIT-41 (minted on main)$' <<<"$out"
out=$(zd mint KIT)
check "a second mint gets KIT-42" grep -q '^minted: KIT-42$' <<<"$out"
out=$(zd next KIT-41 work-on-it 2>&1); rc=$?
check "a minted ID is an open item a session may still be reserved for" test "$rc" = 0
check "list shows the mints" grep -q '^minted by a reconcile: KIT-41 (main) KIT-42 (main)$' <<<"$(zd list)"
# KIT-311: an ID a reconcile minted on its own branch, not yet merged, is a new item with its
# own meaning, so reserve and next refuse it (KIT-303 went to session 94 that way).
g checkout -q -b ledger-reconcile-05
out=$(zd mint KIT)
check "a reconcile on its own branch mints KIT-43" grep -q '^minted: KIT-43$' <<<"$out"
zd next KIT-43 minting-branch >/dev/null 2>&1; rc=$?
check "on the branch that minted it, the ID is not refused" test "$rc" = 0
g checkout -q main
err=$(zd reserve KIT-43 other-task 2>&1 >/dev/null); rc=$?
check "reserve refuses an ID minted on another branch that has not reached main, exit 2" test "$rc" = 2
check "naming the branch that minted it and next-id's answer (KIT-44)" grep -q '^REFUSED: the item KIT-43 was minted on the branch ledger-reconcile-05, which has not reached main: it is a new item with its own meaning\. Take next-id KIT.s answer, KIT-44, or an open item no other session holds\.$' <<<"$err"
check "and records nothing" bash -c '! grep -q "\"KIT-43\", \"slug\"\|other-task" "$0"' "$DZ/ledger/dec.json"
err=$(zd next KIT43 other-task 2>&1 >/dev/null); rc=$?
check "next gives the same refusal, the item written without its hyphen too" grep -q '^REFUSED: the item KIT-43 was minted on the branch ledger-reconcile-05' <<<"$err"
out=$(zd next-id KIT)
check "next-id agrees: KIT-44" grep -q '^next: KIT-44$' <<<"$out"
out=$(zd reserve KIT-44 other-task 2>&1); rc=$?
check "reserve allows the next free one, KIT-44" test "$rc" = 0
check "and hands it a session" grep -q '^branch: session-.*-kit44-other-task$' <<<"$out"
printf '### KIT-43 — an item the reconcile added\n' >> KIT_OPEN_ITEMS.md
g add KIT_OPEN_ITEMS.md && g commit -qm "The reconcile merges KIT-43"
zd next KIT-43 work-on-it >/dev/null 2>&1; rc=$?
check "once the mint is on main's open items, a session may be reserved for it" test "$rc" = 0
g checkout -q -b ledger-reconcile-06
zd mint KIT >/dev/null; zd mint KIT >/dev/null
g checkout -q main
printf '### KIT-460 — a longer number, a different item\n' >> KIT_OPEN_ITEMS.md
g add KIT_OPEN_ITEMS.md && g commit -qm "An item whose number starts with 46"
err=$(zd next KIT-46 another 2>&1 >/dev/null); rc=$?
check "a minted ID still off main is refused, though main names KIT-460 (KIT-46, minted on ledger-reconcile-06)" grep -q '^REFUSED: the item KIT-46 was minted on the branch ledger-reconcile-06' <<<"$err"
printf '{\n  "project": "Dec",\n  "tier": "full"\n}\n' > .ledger/ledger.json
err=$(zd next-id KIT 2>&1 >/dev/null); rc=$?
check "next-id refuses a ledger.json with no prefix, as it cannot name the Ledger files" test "$rc" = 2
g checkout -q -- .ledger/ledger.json
cd "$WORK" || exit 1

# ================= KIT-470: next-id and mint count only the item files, not the journal
# A close-out that cites an example ID in a test note (SESSION-96 cited KIT-460) must not
# move the next number; the item files, a reservation, a mint and a branch name still do.
ITEMS="$TMP/items"
IZ="$TMP/items-zeroe"
zi() { ZEROE_AGENTIC_DIR="$IZ" python3 -I "$SCRIPT" "$@"; }
g init -q "$ITEMS" && cd "$ITEMS" || exit 1
mkdir -p .ledger docs/briefs docs/bugs
printf '{\n  "project": "Items",\n  "prefix": "KIT",\n  "tier": "full",\n  "session": 1,\n  "mirror": { "adapter": "none" }\n}\n' > .ledger/ledger.json
printf '# Open items\n### KIT-5 — an open item\n' > KIT_OPEN_ITEMS.md
printf '# BRIEF 01\nGoal: test next-id with KIT-800 as an example.\n' > docs/briefs/BRIEF-session-01-a.md
printf '# SESSION 01\nA test note cites KIT-900 as an example ID.\n' > docs/briefs/SESSION-01-close-out.md
g add -A && g commit -qm "Items and a close-out citing an example ID"
out=$(zi next-id KIT --offline)
check "a close-out and a brief citing KIT-900 and KIT-800 do not move next-id: KIT-6" grep -q '^next: KIT-6$' <<<"$out"
check "the highest in use is the open item, from a Ledger file" grep -q '^highest in use: KIT-5 (a Ledger file)$' <<<"$out"
out=$(zi mint KIT --offline)
check "nor mint: it mints KIT-6" grep -q '^minted: KIT-6$' <<<"$out"
out=$(zi next-id KIT --offline)
check "a recorded mint still counts: KIT-7" grep -q '^next: KIT-7$' <<<"$out"
printf '| Node | Status |\n|---|---|\n| KIT-20 | Current |\n' > docs/KIT_BUILD_STATUS.md
g add -A && g commit -qm "The scoreboard"
out=$(zi next-id KIT --offline)
check "an ID on the scoreboard still counts: KIT-21" grep -q '^next: KIT-21$' <<<"$out"
printf '### V-1 — about KIT-22\n' > KIT_VARIANCE_LOG.md
printf '### BUG-1 — found under KIT-23\n' > docs/bugs/bugs_log.md
g add -A && g commit -qm "The variance log and the bugs log"
out=$(zi next-id KIT --offline)
check "the variance log and the bugs log still count: KIT-24" grep -q '^next: KIT-24$' <<<"$out"
printf '### KIT-30 — a later open item\n' >> KIT_OPEN_ITEMS.md
g add KIT_OPEN_ITEMS.md && g commit -qm "A later open item"
out=$(zi next-id KIT --offline)
check "a new ID in the open items still counts: KIT-31" grep -q '^next: KIT-31$' <<<"$out"
zi reserve KIT-40 reserved-item --offline >/dev/null
out=$(zi next-id KIT --offline)
check "a reservation's item still counts: KIT-41" grep -q '^next: KIT-41$' <<<"$out"
g branch session-09-kit50-on-a-branch
out=$(zi next-id KIT --offline)
check "a session branch name still counts (kit50): KIT-51" grep -q '^next: KIT-51$' <<<"$out"
out=$(zi mint KIT --offline)
check "and mint agrees: KIT-51" grep -q '^minted: KIT-51$' <<<"$out"
mkdir -p "$TMP/itemsgrepfail"
printf '#!/bin/bash\nfor a in "$@"; do [ "$a" = grep ] && { echo "grep broke" >&2; exit 2; }; done\nexec "%s" "$@"\n' \
  "$(command -v git)" > "$TMP/itemsgrepfail/git"
chmod +x "$TMP/itemsgrepfail/git"
err=$(PATH="$TMP/itemsgrepfail:$PATH" ZEROE_AGENTIC_DIR="$IZ" python3 -I "$SCRIPT" next-id KIT --offline 2>&1 >/dev/null); rc=$?
check "files that cannot be read still make next-id refuse, exit 2" test "$rc" = 2
check "saying the Ledger files could not be read" grep -q '^REFUSED: could not read the Ledger files for KIT- items (git grep failed: grep broke)$' <<<"$err"
err=$(PATH="$TMP/itemsgrepfail:$PATH" ZEROE_AGENTIC_DIR="$IZ" python3 -I "$SCRIPT" mint KIT --offline 2>&1 >/dev/null); rc=$?
check "and mint refuse too, exit 2" test "$rc" = 2
cd "$WORK" || exit 1

# ================= KIT-472: a minted ID reaches main only through the item files
# A close-out on main that cites an ID is not proof that the mint merged: only an open item,
# a status line, a variance, a bug or ledger.json on main is. Else reserve could hand out
# an ID a reconcile minted on a branch that has not merged.
ONMAIN="$TMP/onmain"
OZ="$TMP/onmain-zeroe"
zo() { ZEROE_AGENTIC_DIR="$OZ" python3 -I "$SCRIPT" "$@"; }
g init -q "$ONMAIN" && cd "$ONMAIN" || exit 1
mkdir -p .ledger docs/briefs docs/bugs
printf '{\n  "project": "OnMain",\n  "prefix": "KIT",\n  "tier": "full",\n  "session": 1,\n  "mirror": { "adapter": "none" }\n}\n' > .ledger/ledger.json
printf '# Open items\n### KIT-5 — an open item\n' > KIT_OPEN_ITEMS.md
g add -A && g commit -qm "An open item"
g checkout -q -b ledger-reconcile-02
out=$(zo mint KIT --offline)
check "a reconcile on an unmerged branch mints KIT-6" grep -q '^minted: KIT-6$' <<<"$out"
g checkout -q main
printf '# SESSION 01\nA test note cites KIT-6 before its mint has merged.\n' > docs/briefs/SESSION-01-close-out.md
g add -A && g commit -qm "A close-out on main citing KIT-6"
err=$(zo reserve KIT-6 other-task --offline 2>&1 >/dev/null); rc=$?
check "reserve still refuses KIT-6, cited only in a close-out on main, exit 2" test "$rc" = 2
check "naming the unmerged branch that minted it" grep -q '^REFUSED: the item KIT-6 was minted on the branch ledger-reconcile-02, which has not reached main' <<<"$err"
printf '### KIT-6 — the item the reconcile added\n' >> KIT_OPEN_ITEMS.md
g add KIT_OPEN_ITEMS.md && g commit -qm "The reconcile merges KIT-6"
out=$(zo reserve KIT-6 work-on-it --offline 2>&1); rc=$?
check "once KIT-6 is in main's open items, reserve lets it through" test "$rc" = 0
check "and hands it a session" grep -q '^branch: session-.*-kit6-work-on-it$' <<<"$out"
g checkout -q -b ledger-reconcile-03
zo mint KIT --offline >/dev/null
g checkout -q main
mkdir -p "$TMP/onmaingrepfail"
printf '#!/bin/bash\nfor a in "$@"; do [ "$a" = grep ] && { echo "grep broke" >&2; exit 2; }; done\nexec "%s" "$@"\n' \
  "$(command -v git)" > "$TMP/onmaingrepfail/git"
chmod +x "$TMP/onmaingrepfail/git"
err=$(PATH="$TMP/onmaingrepfail:$PATH" ZEROE_AGENTIC_DIR="$OZ" python3 -I "$SCRIPT" reserve KIT-7 x --offline 2>&1 >/dev/null); rc=$?
check "item files on main that cannot be read make reserve refuse a minted ID, exit 2" test "$rc" = 2
check "saying the Ledger files on main could not be read" grep -q '^REFUSED: could not read the Ledger files on refs/heads/main for KIT-7 (git grep failed: grep broke)$' <<<"$err"
cd "$WORK" || exit 1

# ================= a Project Ledger 1.0 repo with no reservations file (migration)
LEGACY="$TMP/legacy"
g init -q "$LEGACY" && cd "$LEGACY" || exit 1
mkdir -p .ledger docs/briefs
printf '{\n  "project": "Old",\n  "prefix": "OLD",\n  "tier": "full",\n  "session": 2,\n  "mirror": { "adapter": "none" }\n}\n' > .ledger/ledger.json
printf 'x\n' > docs/briefs/BRIEF-session-01-a.md; printf 'x\n' > docs/briefs/SESSION-01-close-out.md
printf 'x\n' > docs/briefs/BRIEF-session-02-b.md; printf 'x\n' > docs/briefs/SESSION-02-close-out.md
g add -A && g commit -qm "A 1.0 ledger"
out=$(zl next EX-3 go)
check "a 1.0 repo with no remote: next is 03, from the counter and the journal" grep -q '^session: 03$' <<<"$out"
out=$(zl list)
check "a 1.0 repo shows nothing waiting (its sessions were closed by 1.0)" grep -q '^merged, not reconciled: none$' <<<"$out"

# ================= wrong-typed files give a clear error, never a crash
BAD="$TMP/bad-zeroe"
mkdir -p "$BAD/ledger"
printf '{"repo": "old", "reservations": {"06": "x"}}\n' > "$BAD/ledger/old.json"
err=$(ZEROE_AGENTIC_DIR="$BAD" zl next EX-3 go --repo-key old 2>&1 >/dev/null)
check "a reservations file with an object where a list belongs names the file" \
  grep -q "REFUSED: .*/bad-zeroe/ledger/old.json has the wrong shape: \"reservations\" must be a list" <<<"$err"
check "and no Python traceback" bash -c '! grep -q Traceback <<<"$1"' _ "$err"
printf '[{"session": 6}]\n' > "$BAD/ledger/old.json"
err=$(ZEROE_AGENTIC_DIR="$BAD" zl next EX-3 go --repo-key old 2>&1 >/dev/null)
check "a reservations file that is a list names the file" \
  grep -q "REFUSED: .*/bad-zeroe/ledger/old.json has the wrong shape: it must be a JSON object" <<<"$err"
printf '{"reservations": [{"session": "6"}]}\n' > "$BAD/ledger/old.json"
err=$(ZEROE_AGENTIC_DIR="$BAD" zl next EX-3 go --repo-key old 2>&1 >/dev/null)
check "a reservation whose session is not a number names the file" \
  grep -q "REFUSED: .*/bad-zeroe/ledger/old.json has the wrong shape: reservation 1 has a \"session\"" <<<"$err"
printf '{\n  "project": "Old",\n  "session": [2]\n}\n' > .ledger/ledger.json
g add .ledger/ledger.json && g commit -qm "A broken counter"
err=$(zl next EX-3 go 2>&1 >/dev/null)
check "a ledger.json on main with a wrong-typed counter names the file and the branch" \
  grep -q 'REFUSED: .ledger/ledger.json on refs/heads/main has the wrong shape: "session" must be a whole number' <<<"$err"
check "and no Python traceback" bash -c '! grep -q Traceback <<<"$1"' _ "$err"

# ================= every git call switches core.fsmonitor off (a stub git logs the calls)
REAL_GIT=$(command -v git)
mkdir -p "$TMP/stub"
# For the ls-remote call it also logs the ceiling, the prompt setting and GIT_DIR.
printf '#!/bin/bash\nprintf "%%s\\n" "$*" >> "%s"\ncase " $* " in *" ls-remote "*) printf "ceiling=%%s prompt=%%s gitdir=%%s\\n" "$GIT_CEILING_DIRECTORIES" "$GIT_TERMINAL_PROMPT" "$GIT_DIR" >> "%s" ;; esac\nexec "%s" "$@"\n' \
  "$TMP/git-calls.log" "$TMP/ls-remote-env.log" "$REAL_GIT" > "$TMP/stub/git"
chmod +x "$TMP/stub/git"
cd "$WORK" || exit 1
PATH="$TMP/stub:$PATH" zl list --offline >/dev/null 2>&1
# GIT_DIR set by whoever starts the script: the ls-remote call must drop it.
GIT_DIR="$WORK/.git" PATH="$TMP/stub:$PATH" zl next EX-50 stubbed >/dev/null 2>&1
check "the stub saw the script's git calls" test -s "$TMP/git-calls.log"
check "every git call starts with -c core.fsmonitor=false, as restore-sessions does" \
  bash -c '! grep -v "^-c core.fsmonitor=false -C " "$1"' _ "$TMP/git-calls.log"
check "ls-remote allows only https, ssh and file, and takes the URL after --" \
  grep -q -- "-c protocol.allow=never -c protocol.https.allow=always -c protocol.ssh.allow=always -c protocol.file.allow=always ls-remote --heads -- $ORIGIN\$" "$TMP/git-calls.log"
check "ls-remote runs from a folder outside the repo, not in it" \
  bash -c 'grep -q " ls-remote " "$1" && ! grep " ls-remote " "$1" | grep -qF -- "-C $2 "' _ "$TMP/git-calls.log" "$(cd "$WORK" && pwd -P)"
check "with a ceiling so git finds no repo above it, and no terminal prompt" \
  grep -q '^ceiling=/.* prompt=0 gitdir=$' "$TMP/ls-remote-env.log"

# ================= a git call that hangs at the merge check is a refusal, not a traceback
# A stub git hangs at merge-base and passes everything else to the real git. The timeout is
# set to 4 seconds, so the test does not wait the default 30, and a busy Mac still finishes
# the git calls before merge-base inside it.
mkdir -p "$TMP/hang"
printf '#!/bin/bash\nfor a in "$@"; do [ "$a" = merge-base ] && exec sleep 40; done\nexec "%s" "$@"\n' \
  "$REAL_GIT" > "$TMP/hang/git"
chmod +x "$TMP/hang/git"
g checkout -q -b ledger-reconcile-timeout main
SECONDS=0
err=$(ZEROE_LEDGER_GIT_TIMEOUT=4 PATH="$TMP/hang:$PATH" python3 -I "$SCRIPT" reconcile 6 "$M06" 2>&1 >/dev/null); rc=$?
took=$SECONDS
check "a hanging merge-base check exits 2 (refused)" test "$rc" = 2
check "and prints a REFUSED: line saying the check did not finish" grep -q '^REFUSED: could not check that .* git merge-base took longer than 4 seconds' <<<"$err"
check "and no Python traceback" bash -c '! grep -q Traceback <<<"$1"' _ "$err"
check "and it stops at the set timeout, not 30 seconds (took ${took}s)" test "$took" -lt 20

# A git grep that fails (exit 2) must not read as "no Markdown file names the number".
mkdir -p "$TMP/grepfail"
printf '#!/bin/bash\nfor a in "$@"; do [ "$a" = grep ] && { echo "grep broke" >&2; exit 2; }; done\nexec "%s" "$@"\n' \
  "$REAL_GIT" > "$TMP/grepfail/git"
chmod +x "$TMP/grepfail/git"
err=$(PATH="$TMP/grepfail:$PATH" python3 -I "$SCRIPT" next-id EX --offline 2>&1 >/dev/null); rc=$?
check "a failing git grep makes next-id refuse, exit 2, not mint a number that exists" test "$rc" = 2
check "saying the Ledger files could not be read" grep -q '^REFUSED: could not read the Ledger files for EX- items (git grep failed: grep broke)$' <<<"$err"
PATH="$TMP/grepfail:$PATH" python3 -I "$SCRIPT" next EX-99 grep-fails --offline >/dev/null 2>&1; rc=$?
check "next does not read the Markdown files at all, so the broken grep does not stop it" test "$rc" = 0
g checkout -q main

# ================= adopting a repo: Ledger creates its own files, never touches the repo's
# Bootstrap is instructions in SKILL.md; no code in the helper script writes or seeds the
# Ledger's files. So this part checks two things. First, what the code does do in an
# adopted repo: reconcile writes only .ledger/ledger.json, leaves a ROADMAP.md
# byte-identical, and keeps an existing "adopted" map as it is (KIT-62, point 4:
# an adopted map is honoured). Second, by reading, that the skill and the CLAUDE.md block
# say the rule, so a later edit cannot drop it unnoticed.
ADOPT="$TMP/adopt"
g init -q "$ADOPT"
cd "$ADOPT" || exit 1
mkdir -p .ledger docs/briefs
printf '# Roadmap\n\n- [ ] Sign-in page\n- [x] Landing page\n' > ROADMAP.md
cat > .ledger/ledger.json <<'__FIXTURE_END__'
{
  "project": "Adopted",
  "prefix": "ADOPT",
  "slug": "adopted",
  "tier": "full",
  "session": 0,
  "adopted": {
    "note": "Kept from an earlier edition.",
    "tasks": "plan/old-plan.md"
  },
  "mirror": { "adapter": "none" }
}
__FIXTURE_END__
g add -A && g commit -qm "A repo with its own roadmap"
roadmap_before=$(shasum ROADMAP.md)
adopted_before=$(python3 -I -c 'import json; print(json.dumps(json.load(open(".ledger/ledger.json"))["adopted"], sort_keys=True))')
g checkout -q -b session-01-ad1-first
printf '# BRIEF 01\n' > docs/briefs/BRIEF-session-01-first.md
printf '# SESSION 01\n' > docs/briefs/SESSION-01-close-out.md
g add docs/briefs && g commit -qm "Open and close session 01"
g checkout -q main
g merge -q --no-ff -m "Merge session 01: AD-1, first (#1)" session-01-ad1-first
MA1=$(g rev-parse HEAD)
g checkout -q -b ledger-reconcile-01
out=$(zl reconcile 1 "$MA1" --repo-key adopt-demo 2>&1)
check "reconcile 01 succeeds in the adopted repo" grep -q '^counter: 0 -> 1' <<<"$out"
check "ROADMAP.md is byte-identical after reconcile (same hash before and after)" \
  test "$roadmap_before" = "$(shasum ROADMAP.md)"
check "reconcile changed only .ledger/ledger.json" \
  test "$(g status --porcelain | sed 's/^...//')" = ".ledger/ledger.json"
check "the existing adopted map is kept as it is" \
  test "$adopted_before" = "$(python3 -I -c 'import json; print(json.dumps(json.load(open(".ledger/ledger.json"))["adopted"], sort_keys=True))')"
g checkout -q main
cd "$WORK" || exit 1

SKILL_MD="$HERE/SKILL.md"
BLOCK_MD="$HERE/templates/CLAUDE-ledger-block.md"
check "the skill no longer prefers ADOPT or LEAVE over CREATE" bash -c '! grep -q "prefer ADOPT or LEAVE" "$1"' _ "$SKILL_MD"
check "the skill makes CREATE the default for every role" grep -q 'creates its own standard file for every' "$SKILL_MD"
check "the skill seeds once with a Seeded from line" grep -q 'Seeded from `<path>` at `<commit>`' "$SKILL_MD"
check "the skill never edits, moves or deletes a seed file" grep -q 'never edited, moved or deleted' "$SKILL_MD"
check "the skill honours an existing adopted map" grep -q 'already has an `adopted` map' "$SKILL_MD"
check "the CLAUDE.md block names the Ledger files as the ones to update" grep -q "The Ledger's own files are the ones to update" "$BLOCK_MD"
check "the CLAUDE.md block says seeded-from files are history only" grep -q 'Those files are history only' "$BLOCK_MD"

# Decision 80: in a loop repo the edition is used by name; the plain phrases stay with
# Project Ledger outside the loop.
DESC=$(sed -n '2,/^---$/{/^description:/p;}' "$SKILL_MD")
check "the skill has a description line" test -n "$DESC"
check "its description no longer claims \"where are we\"" bash -c '! grep -qi "where are we" <<<"$1"' _ "$DESC"
check "nor \"open a session\" or \"close a session\"" bash -c '! grep -qiE "(open|close) a session" <<<"$1"' _ "$DESC"
check "it says the edition is used by name in a loop repo" grep -q 'In a loop repo this edition is used by name' <<<"$DESC"
check "it gives plain /ledger to Project Ledger outside the loop (decision 80)" grep -q 'plain /ledger, belong to Project Ledger.*outside the loop (decision 80' <<<"$DESC"
check "it keeps the coordinator's reserve, open, close, reconcile, status, sync and digest" \
  bash -c 'for w in "reserves a session number" "opens or closes its Ledger session" reconciles status sync digest; do grep -q "$w" <<<"$1" || exit 1; done' _ "$DESC"
check "the reserve step says the item comes from next-id" grep -q 'The item is either a new ID taken from' "$SKILL_MD"
check "or is an open item no other session holds" grep -q 'or an existing open item that no other' "$SKILL_MD"
check "and that a Markdown mention never blocks" grep -q 'A Markdown mention never blocks' "$SKILL_MD"
check "the reserve step no longer says any Markdown file blocks" bash -c '! grep -q "or any Markdown file in the checkout" "$0"' "$SKILL_MD"

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; else echo "$fails check(s) wrong."; exit 1; fi
