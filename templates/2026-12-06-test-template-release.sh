#!/usr/bin/env bash
# Tests the starter template's release setup (plan task "Add the release setup to the starter
# template"): the pre-push guard (and that it matches the repo's own hooks/pre-push), the
# checks-and-release workflow and the check.sh placeholder. It never runs the deploy step.
# No network, no GitHub, no Orca. Exits non-zero if any check fails.
# Needs bash, git and ruby (for the YAML). Runs actionlint and shellcheck if they are installed.
#
# Run from anywhere: bash templates/2026-12-06-test-template-release.sh
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
tpl="$here/project"
wf="$tpl/.github/workflows/2026-12-06-checks-and-release.yml"
hook="$tpl/hooks/pre-push"
check="$tpl/scripts/check.sh"

fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/test-template-release.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

echo "== Files exist"
for f in "$wf" "$hook" "$check" "$tpl/README.md" "$tpl/CLAUDE.md" "$tpl/AGENTS.md"; do
  if [ -f "$f" ]; then pass "exists: ${f#"$here"/}"; else fail "missing: ${f#"$here"/}"; fi
done
[ "$fails" -eq 0 ] || { echo "Stopping: files are missing."; exit 1; }

echo "== Shell syntax"
if sh -n "$hook"; then pass "sh -n hooks/pre-push"; else fail "sh -n hooks/pre-push"; fi
if bash -n "$check"; then pass "bash -n scripts/check.sh"; else fail "bash -n scripts/check.sh"; fi
if bash -n "$0"; then pass "bash -n this test"; else fail "bash -n this test"; fi
if command -v shellcheck >/dev/null 2>&1; then
  # pre-push reads the four fields git gives each ref and uses one; ref names hold no
  # backslashes. So SC2034 (unused) and SC2162 (read without -r) are expected there only.
  if shellcheck -e SC2034,SC2162 "$hook" && shellcheck "$check" "$0"; then pass "shellcheck"; else fail "shellcheck"; fi
else
  echo "SKIP: shellcheck is not installed"
fi

echo "== Pre-push guard"
cp "$hook" "$tmp/pre-push"
chmod +x "$tmp/pre-push"
z=0000000000000000000000000000000000000000
s=1111111111111111111111111111111111111111
# expect <name> <wanted exit code> <wanted text in stderr, or empty> <stdin>
expect() {
  local name="$1" want="$2" text="$3" input="$4" got err
  err="$(printf '%s' "$input" | "$tmp/pre-push" origin git@example.invalid:o/r.git 2>&1 >/dev/null)"
  got=$?
  echo "  $name -> exit $got${err:+, says: $err}"
  if [ "$got" -ne "$want" ]; then fail "$name: exit $got, wanted $want"; return; fi
  if [ -n "$text" ] && ! printf '%s' "$err" | grep -q "$text"; then
    fail "$name: message lacks '$text'"; return
  fi
  pass "$name"
}
expect "push to main is allowed" 0 "" \
  "refs/heads/main $s refs/heads/main $z
"
expect "push to prod is refused" 1 "pushes to prod are not allowed" \
  "refs/heads/main $s refs/heads/prod $z
"
expect "push to a feature branch is allowed" 0 "" \
  "refs/heads/task-1 $s refs/heads/task-1 $z
"
expect "prod as the second ref of one push is refused" 1 "pushes to prod" \
  "refs/heads/task-1 $s refs/heads/task-1 $z
refs/heads/main $s refs/heads/prod $z
"
expect "a branch named prod-notes is allowed" 0 "" \
  "refs/heads/prod-notes $s refs/heads/prod-notes $z
"
expect "nothing to push is allowed" 0 "" ""

# The template's guard and this repo's own guard must stay the same file, so neither drifts.
repo_hook="$here/../hooks/pre-push"
if [ ! -f "$repo_hook" ]; then
  fail "hooks/pre-push is missing at the top of the repo"
elif cmp -s "$hook" "$repo_hook"; then
  pass "templates/project/hooks/pre-push is identical to hooks/pre-push"
else
  fail "templates/project/hooks/pre-push differs from hooks/pre-push. Make them the same file again."
  diff "$repo_hook" "$hook" | sed 's/^/  /'
fi

echo "== Workflow YAML"
if ! command -v ruby >/dev/null 2>&1; then
  fail "ruby is not installed, so the YAML cannot be parsed"
else
  # Ruby reads the YAML, checks its shape and writes out the two run steps for the checks below:
  # the check step is run, the deploy step is only read.
  if ruby -ryaml -e '
    f, out = ARGV
    raw = File.read(f)
    doc = YAML.safe_load(raw)
    bad = 0
    ok = ->(cond, msg) { puts((cond ? "PASS: " : "FAIL: ") + msg); bad += 1 unless cond }
    ok.(doc.is_a?(Hash), "parses as YAML")
    on = doc["on"] || doc[true]   # YAML 1.1 reads the bare key on as true
    ok.(on.is_a?(Hash), "has triggers")
    on ||= {}
    ok.(on.keys.sort == ["pull_request", "push"], "triggers are pull_request and push only")
    ok.((on.dig("pull_request", "branches") || []).sort == ["main", "prod"], "pull requests into main and prod run it")
    ok.((on.dig("push", "branches") || []).sort == ["main", "prod"], "a push to main or prod runs it, so main is checked after every merge")
    ok.(raw !~ /pull_request_target/, "no pull_request_target trigger anywhere")
    ok.(doc["permissions"] == {"contents" => "read"}, "top-level permissions are contents: read only")
    jobs = doc["jobs"] || {}
    ok.(jobs.keys.sort == ["checks", "deploy"], "two jobs: checks and deploy")
    c = jobs["checks"] || {}
    d = jobs["deploy"] || {}
    ok.(c["permissions"].nil?, "checks job asks for no extra permissions")
    ok.(c["if"].nil?, "checks job runs on every trigger")
    ok.(Array(d["needs"]) == ["checks"], "deploy runs only after checks pass")
    cond = d["if"].to_s
    ok.(cond.include?("github.event_name == '\''push'\''") && cond.include?("github.ref == '\''refs/heads/prod'\''") && !cond.include?("||"),
        "deploy runs only on a push to prod")
    env = d["environment"]
    env = env["name"] if env.is_a?(Hash)
    ok.(env == "production", "deploy uses the production environment")
    ok.(d["permissions"].is_a?(Hash), "deploy sets its own permissions block")
    # Every action pinned to a full commit SHA with its version in a comment.
    uses_lines = raw.lines.select { |l| l =~ /^\s*-?\s*uses:/ }
    ok.(!uses_lines.empty?, "uses at least one action")
    uses_lines.each do |l|
      ok.(l =~ /uses:\s*\S+@[0-9a-f]{40}\s+#\s*v\d/, "pinned to a SHA with a version comment: #{l.strip}")
    end
    # Secrets are named, never given, and none is read outside a comment yet.
    code = raw.lines.reject { |l| l =~ /^\s*#/ }.join
    ok.(code !~ /\$\{\{\s*secrets\./, "no secret is read outside a comment")
    ok.(raw !~ /(ghp_|gho_|github_pat_|AKIA[0-9A-Z]{16}|-----BEGIN|xox[bp]-)/, "no secret-looking value in the file")
    # Write out the run steps: the check step to run, the deploy step to read.
    cstep = (c["steps"] || []).find { |s| s["run"].to_s.include?("scripts/check.sh") }
    ok.(!cstep.nil?, "checks job has a step that runs scripts/check.sh")
    File.write(File.join(out, "check-step.sh"), cstep["run"]) if cstep
    # A mandatory event-based scan, plus any custom project check.
    csteps = c["steps"] || []
    scan = csteps.find { |s| s["run"].to_s.include?("jscpd@5.4.3") }
    ok.(scan && !scan["if"] && !scan["continue-on-error"] && csteps.index(scan) > csteps.index(cstep), "required scan follows project checks")
    dupstep = csteps.find { |s| s["run"].to_s.include?("npm run dupcheck") }
    ok.(!dupstep.nil? && csteps.index(dupstep) > csteps.index(cstep).to_i, "checks job runs npm run dupcheck, after scripts/check.sh")
    cco = csteps.find { |s| s["uses"].to_s.start_with?("actions/checkout@") } || {}
    ok.((cco["with"] || {})["fetch-depth"] == 0, "the checks job checks out with fetch-depth: 0, so origin/main is there")
    ok.(!(d["steps"] || []).any? { |s| s["run"].to_s.match?(/dupcheck|jscpd/) }, "the deploy job does not run dupcheck")
    File.write(File.join(out, "dupcheck-step.sh"), dupstep["run"]) if dupstep
    dsteps = d["steps"] || []
    dstep = dsteps.find { |s| s["name"].to_s.start_with?("Deploy") }
    ok.(dstep && dstep["run"], "deploy job has the deploy run step")
    # The smoke test comes after the deploy step, and is the last step: a deploy that
    # "succeeds" while the site is broken still fails the job.
    sstep = dsteps.last
    ok.(sstep && sstep["run"].to_s.include?("scripts/smoke.sh") && dsteps.index(sstep) > dsteps.index(dstep).to_i,
        "deploy job ends with scripts/smoke.sh, after the deploy step")
    ok.(sstep && sstep.dig("env", "PRODUCTION_URL").to_s.include?("vars.PRODUCTION_URL"),
        "the smoke step reads the address from the variable PRODUCTION_URL, not a secret")
    ok.(dsteps.any? { |s| s["uses"].to_s.start_with?("actions/checkout@") }, "deploy job checks out the code, so scripts/smoke.sh is there")
    File.write(File.join(out, "deploy-step.sh"), dstep["run"]) if dstep && dstep["run"]
    exit(bad.zero? ? 0 : 1)
  ' "$wf" "$tmp"; then
    pass "workflow shape"
  else
    fail "workflow shape (see the FAIL lines above)"
  fi
fi

if command -v actionlint >/dev/null 2>&1; then
  if actionlint "$wf"; then pass "actionlint"; else fail "actionlint"; fi
else
  echo "SKIP: actionlint is not installed"
fi

echo "== Workflow steps: the check step run locally the way GitHub runs a bash step, the deploy step read"
# GitHub runs "shell: bash" steps as: bash --noprofile --norc -eo pipefail <file>
run_step() { (cd "$1" && bash --noprofile --norc -eo pipefail "$2" 2>&1); }
if [ -f "$tmp/check-step.sh" ]; then
  mkdir -p "$tmp/no-script" "$tmp/placeholder/scripts" "$tmp/filled/scripts"
  out="$(run_step "$tmp/no-script" "$tmp/check-step.sh")"; rc=$?
  echo "  no scripts/check.sh -> exit $rc: $out"
  if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q "scripts/check.sh is missing"; then
    pass "checks fail clearly when scripts/check.sh is missing"
  else fail "checks with no scripts/check.sh"; fi

  cp "$check" "$tmp/placeholder/scripts/check.sh"
  out="$(run_step "$tmp/placeholder" "$tmp/check-step.sh")"; rc=$?
  echo "  template placeholder -> exit $rc: $out"
  if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q "still the template placeholder"; then
    pass "checks fail clearly while check.sh is the placeholder"
  else fail "checks with the placeholder check.sh"; fi

  printf '%s\n' '#!/usr/bin/env bash' 'echo "all project checks passed"' > "$tmp/filled/scripts/check.sh"
  out="$(run_step "$tmp/filled" "$tmp/check-step.sh")"; rc=$?
  echo "  filled-in check.sh -> exit $rc: $out"
  if [ "$rc" -eq 0 ]; then pass "checks pass once check.sh passes"; else fail "checks with a passing check.sh"; fi
else
  fail "no check step was extracted"
fi
# The dupcheck step, run with a stand-in npm: the mandatory scan is tested separately. Without a custom
# dupcheck script, and passes or fails with npm run dupcheck (KIT-191).
if [ -f "$tmp/dupcheck-step.sh" ]; then
  mkdir -p "$tmp/npm-stub" "$tmp/dup-none" "$tmp/dup-has"
  # The stand-in's own $1 and $2 are meant to stay unexpanded here.
  # shellcheck disable=SC2016
  printf '%s\n' '#!/usr/bin/env bash' \
    'if [ "$1 $2" = "pkg get" ]; then if grep -q "\"dupcheck\"" package.json; then echo "\"jscpd\""; else echo "{}"; fi; exit 0; fi' \
    'if [ "$1 $2" = "run dupcheck" ]; then echo "ran dupcheck"; exit "${DUP_RC:-0}"; fi' \
    'exit 9' > "$tmp/npm-stub/npm"
  chmod +x "$tmp/npm-stub/npm"
  printf '{"scripts":{"test":"true"}}\n' > "$tmp/dup-none/package.json"
  cp "$tpl/package.json" "$tmp/dup-has/package.json"
  out="$(PATH="$tmp/npm-stub:$PATH" run_step "$tmp/dup-none" "$tmp/dupcheck-step.sh")"; rc=$?
  if [ "$rc" -eq 0 ] && [ -z "$out" ]; then
    pass "no custom script needed after the mandatory scan"
  else fail "dupcheck step with no dupcheck script -> exit $rc: $out"; fi
  out="$(PATH="$tmp/npm-stub:$PATH" DUP_RC=0 run_step "$tmp/dup-has" "$tmp/dupcheck-step.sh")"; rc=$?
  if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q "ran dupcheck"; then
    pass "dupcheck step runs npm run dupcheck and passes when it passes"
  else fail "dupcheck step with a passing dupcheck -> exit $rc: $out"; fi
  out="$(PATH="$tmp/npm-stub:$PATH" DUP_RC=1 run_step "$tmp/dup-has" "$tmp/dupcheck-step.sh")"; rc=$?
  if [ "$rc" -ne 0 ]; then pass "dupcheck step fails when npm run dupcheck finds a new copy"
  else fail "dupcheck step passed while npm run dupcheck failed: $out"; fi
else
  fail "no dupcheck step was extracted"
fi
# The deploy step is read, never run. If someone puts a real deploy command into the template,
# running it here would deploy from a laptop.
if [ -f "$tmp/deploy-step.sh" ]; then
  last="$(grep -v '^[[:space:]]*$' "$tmp/deploy-step.sh" | tail -n 1 | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  echo "  deploy step (read, not run) ends with: $last"
  if grep -q "No deploy step yet" "$tmp/deploy-step.sh"; then
    pass "deploy step holds the placeholder message"
  else fail "deploy step lacks the placeholder message 'No deploy step yet'"; fi
  if [ "$last" = "exit 1" ]; then
    pass "deploy step ends in exit 1, so a push to prod fails until it is filled in"
  else fail "deploy step does not end in exit 1 (it ends with: $last)"; fi
else
  fail "no deploy step was extracted"
fi

echo "== Docs point at the workflow"
if grep -q "2026-12-06-checks-and-release.yml" "$tpl/CLAUDE.md"; then pass "CLAUDE.md names the workflow"; else fail "CLAUDE.md names the workflow"; fi
if grep -q "git push origin main:prod" "$tpl/README.md"; then pass "README.md says how to create prod"; else fail "README.md says how to create prod"; fi

echo "== Template wording: client facts home and criterion IDs (KIT-242, KIT-556)"
# No template test reads the PRD template before this, so its check sits here beside CLAUDE.md's.
if grep -qF "arrives with the discovery skill" "$tpl/CLAUDE.md"; then
  fail "CLAUDE.md still says the client facts home arrives with the discovery skill"
else pass "CLAUDE.md no longer says the client facts home arrives with the discovery skill"; fi
if grep -qF "\`docs/client/\` if present, or the approved discovery brief" "$tpl/CLAUDE.md" &&
   grep -qF 'If neither source covers the fact, say so and ask' "$tpl/CLAUDE.md"; then
  pass "CLAUDE.md gives approved sources for client facts and asks about gaps"
else fail "CLAUDE.md lacks the client facts sources or guidance on gaps"; fi
prd="$tpl/docs/2026-12-06-prd-template.md"
ac_section="$(awk '/^## /{on=($0=="## 2. Features and acceptance criteria")} on' "$prd")"
# The pattern holds the PRD's own Markdown backticks, which must stay literal.
# shellcheck disable=SC2016
if printf '%s\n' "$ac_section" | grep -qF 'Each criterion starts with its ID, `AC-<n>:`, numbered through the whole PRD'; then
  pass "the PRD template's section 2 gives each criterion an AC-<n>: ID through the whole PRD"
else fail "the PRD template's section 2 lacks the AC-<n>: ID convention"; fi
if printf '%s\n' "$ac_section" | grep -q 'end-to-end test for a criterion is named after its ID.*tests/e2e/AC-[0-9]*\.spec\.ts'; then
  pass "the PRD template's section 2 names the e2e test after the criterion's ID"
else fail "the PRD template's section 2 does not say the e2e test is named after the criterion's ID"; fi

echo "== Backups: the runbook exists and the release checklist names it"
backup="$tpl/docs/runbooks/backup.md"
checklist="$tpl/docs/release-checklist.md"
if [ -f "$backup" ]; then pass "exists: project/docs/runbooks/backup.md"; else fail "missing: project/docs/runbooks/backup.md"; fi
for want in "wrangler d1 time-travel" "wrangler d1 export" "The restore rehearsal" "decision 12" "Another stack"; do
  if grep -qF -- "$want" "$backup" 2>/dev/null; then pass "backup.md names: $want"; else fail "backup.md lacks: $want"; fi
done
# Each item must sit in its own section: the backup before the merge, the rehearsal after it.
section() { awk -v h="$2" '/^## /{on=($0==h)} on' "$1"; }
if section "$checklist" "## Before the merge" | grep -q 'less than a day old.*docs/runbooks/backup\.md'; then
  pass "the checklist asks for a backup less than a day old before the merge"
else fail "the checklist's 'Before the merge' lacks the backup item naming docs/runbooks/backup.md"; fi
if section "$checklist" "## After the merge" | grep -q 'Restore rehearsal.*docs/runbooks/backup\.md'; then
  pass "the checklist asks for the restore rehearsal after the merge"
else fail "the checklist's 'After the merge' lacks the restore rehearsal naming docs/runbooks/backup.md"; fi
if grep -q 'wrangler d1 export <db> --remote --output <file>' "$checklist"; then
  pass "the checklist keeps the Migrations backup step"
else fail "the checklist lost the Migrations backup step"; fi

echo "== AGENTS.md for Codex workers: points at CLAUDE.md and names no client"
# Codex loads AGENTS.md in this directory and follows its pointer to CLAUDE.md. The template's
# pointer must be safe for a public repo. Check neutral examples, kit references and internal IDs. Run the
# separate private overlay for actual names.
agents="$tpl/AGENTS.md"
if grep -q 'CLAUDE\.md' "$agents"; then pass "AGENTS.md names CLAUDE.md"; else fail "AGENTS.md does not name CLAUDE.md"; fi
named="$(grep -noiE '\b(sample-client|demo-customer|zeroe|agent-stack|internal-project)\b|decisions? [0-9]+|\bKIT-[0-9]+|\b(task|ctx)_[0-9a-f]{6,}|^[[:space:]*-]*client[[:space:]*]*:[[:space:]*]*[^[:space:]<*]' "$agents")"
if [ -z "$named" ]; then
  pass "AGENTS.md names no client, internal name or internal ID"
else
  printf '%s\n' "$named" | sed 's/^/  found: /'
  fail "AGENTS.md names a client, internal name or internal ID"
fi
# Keep both pointers identical so they send Codex to the same project rules.
repo_agents="$here/../AGENTS.md"
if [ ! -f "$repo_agents" ]; then
  fail "AGENTS.md is missing at the top of the repo"
elif cmp -s "$repo_agents" "$agents"; then
  pass "templates/project/AGENTS.md matches the root AGENTS.md pointer"
else
  fail "templates/project/AGENTS.md differs from the root AGENTS.md pointer"
  diff -u "$repo_agents" "$agents" | sed 's/^/  /'
fi

echo "== Where the deploy secrets go: never repository secrets, README and workflow agree"
# Production deploy secrets live only in the production environment, limited to prod. A
# repository secret reaches every workflow run, including a pull request run from any branch in
# the repo, so an agent's branch could read it. These checks fail if the README or any comment in
# the workflow sends a deploy secret to repository-level settings, or if the README and the
# deploy step's comment name different places.
# The Ruby program below is in single quotes on purpose: the shell must not expand it.
# shellcheck disable=SC2016
if ! command -v ruby >/dev/null 2>&1; then
  fail "ruby is not installed, so where the deploy secrets go cannot be checked"
elif ruby -e '
  readme_f, wf_f = ARGV
  readme = File.read(readme_f)
  wf = File.read(wf_f)
  bad = 0
  ok = ->(cond, msg) { puts((cond ? "PASS: " : "FAIL: ") + msg); bad += 1 unless cond }

  NEG = /\b(never|not|no|nothing)\b/i
  # Ways of sending a secret to repository-level settings.
  REPO_PLACE = [
    /new repository secret/i,
    /secrets and variables/i,
    /\b(as|in|into|under|to|use)\s+(the\s+|a\s+)?(repo|repository)(-level)?\s+secrets?\b/i,
    /\b(put|store|add|save|keep|set)\b.*\b(repo|repository)\s+secrets?\b/i,
    /\b(repo|repository)(\x27s)?\s+(or\s+[^.]*\s+)?settings\b/i,
    /gh secret set(?!.*(--env|\s-e\s))/i,
  ]
  # One sentence per piece: each line, split after . ! ? : or ;
  def sentences(text)
    text.lines.flat_map { |l| l.split(/(?<=[.!?:;])\s+/) }.map(&:strip).reject(&:empty?)
  end
  # Sentences that name repository-level settings as the place for a secret, with no never/not/no.
  def repo_places(text)
    sentences(text).select { |s| s =~ /secret|credential|token|value/i && REPO_PLACE.any? { |re| s =~ re } && s !~ NEG }
  end
  def env_place?(text)
    text =~ /Settings, Environments, `?production`?/
  end
  def places(text)
    p = []
    p << "the production environment" if env_place?(text)
    p << "repository secrets" unless repo_places(text).empty?
    p
  end
  # A comment block, as one line of text.
  def comment_text(lines)
    lines.map { |l| l.sub(/^\s*#\s?/, "").strip }.join(" ")
  end

  # 1. The README never tells anyone to put a deploy secret in repository secrets.
  hits = repo_places(readme)
  hits.each { |s| puts "  README.md says: #{s}" }
  ok.(hits.empty?, "README.md never sends a deploy secret to repository secrets")

  # 2. No comment in the workflow sends a production secret to repository settings.
  comments = wf.lines.select { |l| l =~ /^\s*#/ }
  hits = repo_places(comment_text(comments))
  hits.each { |s| puts "  workflow comment says: #{s}" }
  ok.(hits.empty?, "no comment in the workflow sends a production secret to repository settings")

  # 3. The deploy step comment and the README name the same place, and only the production
  #    environment, limited to prod.
  wl = wf.lines
  i = wl.index { |l| l =~ /^\s*-\s*name:\s*Deploy/ }
  block = []
  if i
    j = i - 1
    while j >= 0 && wl[j] =~ /^\s*#/
      block.unshift(wl[j]); j -= 1
    end
  end
  dc = comment_text(block)
  ok.(!block.empty?, "the deploy step has a comment saying where its secrets go")
  wp, rp = places(dc), places(readme)
  puts "  deploy step comment names: #{wp.empty? ? "no place" : wp.join(" and ")}"
  puts "  README.md names: #{rp.empty? ? "no place" : rp.join(" and ")}"
  ok.(wp == rp, "the deploy step comment and README.md name the same place for the deploy secrets")
  ok.(wp == ["the production environment"], "that place is the production environment only")
  ok.(dc =~ /limited to the prod branch/ && readme =~ /Selected branches and tags/ && readme =~ /only `prod`/,
      "both limit the production environment to the prod branch")

  # 4. Each workflow comment that points at a README section points at one that exists.
  heads = readme.lines.select { |l| l =~ /^#+\s/ }.map { |l| l.sub(/^#+\s*/, "").strip }
  ptrs = comment_text(comments).scan(/"([^"]+)" in README\.md/).flatten
  ok.(comment_text(block) =~ /"[^"]+" in README\.md/, "the deploy step comment points at a README.md section")
  ptrs.uniq.each { |p| ok.(heads.include?(p), "README.md has the section the workflow points at: \"#{p}\"") }
  exit(bad.zero? ? 0 : 1)
' "$tpl/README.md" "$wf"; then
  pass "deploy secrets: README and workflow"
else
  fail "deploy secrets: README and workflow (see the FAIL lines above)"
fi

echo "== A repo made from the template"
mkdir "$tmp/new-project"
cp -R "$tpl/." "$tmp/new-project/"
if git -C "$tmp/new-project" init -q -b main && git -C "$tmp/new-project" add -A; then
  files="$(git -C "$tmp/new-project" ls-files)"
  printf '%s\n' "$files" | sed 's/^/  /'
  for want in .github/workflows/2026-12-06-checks-and-release.yml scripts/check.sh hooks/pre-push README.md CLAUDE.md AGENTS.md; do
    # Read the whole list. With pipefail, grep -q can give printf a broken pipe on an early match.
    if printf '%s\n' "$files" | grep -Fx "$want" >/dev/null; then pass "new repo has $want"; else fail "new repo lacks $want"; fi
  done
  if [ -x "$tmp/new-project/hooks/pre-push" ]; then pass "hooks/pre-push is executable"; else fail "hooks/pre-push is not executable"; fi
else
  fail "git init of a repo made from the template"
fi

echo
if [ "$fails" -eq 0 ]; then
  echo "All checks passed."
  exit 0
fi
echo "$fails check(s) failed."
exit 1
