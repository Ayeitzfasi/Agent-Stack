# The Codex control

For connected sessions follow [setup-mac](../skills/setup-mac/SKILL.md#install-or-update-the-kit-for-orca-codex) and the [Codex skill map](2026-12-15-codex-skill-map.md). Leave installed hooks and managed settings active. The following reference is for rollback and isolated diagnostics only. Do not apply these steps to a connected installation.

## Historical managed guard rollout (KIT-646, superseded by decision 115)

The following installation and proof steps document the earlier rollout. The simple loop registers no hard-rules guard. Keep existing managed settings unchanged. Orca-connected Codex and Claude Code workers follow the same rules, submit their own pull requests and report through Orca. The sandbox-only handoff below remains available to workers without network or Orca access.

The Codex adapter and the Claude hook use the same guard. Codex 0.177.4 sends both shell tools to
`PreToolUse` as `Bash` with the tool's working directory and the raw command. The adapter passes
that payload to the shared guard and reads its stdout and stderr through separate anonymous
pipes. A successful guard with two empty streams allows the command. Incomplete input, guard
errors and unreadable or invalid decisions block the command. Refusals use fixed reasons and
corrective actions. The guard gets the Orca identity from the session environment.

Keep the existing sandbox settings, approval limits and execpolicy rules during rollout.
The execpolicy proof script still checks the original blanket refusals. After the owner verifies
the installed managed hook on that Mac, the separate floor cutover can replace
the blanket `gh`, `orca` and `git push` refusals with rules for protected refs, merge and deploy forms.
Keep the Git pre-push hook and GitHub protections in place throughout. The floor is a command
prefix check. Keep the merge refusal in the worker floor. For a verified bound coordinator, the
shared guard checks the merge conditions because execpolicy has no Orca role information.

### Owner installation on each Mac

1. Select the reviewed, installed kit revision outside all worker checkouts. The coordinator stages
   the requirements text below and merges it with any existing managed requirements, preserving
   the existing sandbox and approval allowlists. Confirm that `/usr/bin/python3 -I --version`
   works on the target Mac for the adapter's pipe reader. Keep the top-level setting above the
   first table.
   Keep workers in the existing workspace-write sandbox with network access off, Git metadata
   read-only and approvals set to `never`. Record any full-access availability separately.
   Any expansion of the sandbox allowlist belongs to a separate owner decision after verification.

   ```toml
   allow_managed_hooks_only = true

   [features]
   hooks = true

   [hooks]
   managed_dir = "/etc/codex/zeroe-agentic"

   [[hooks.PreToolUse]]
   matcher = "^Bash$"

   [[hooks.PreToolUse.hooks]]
   type = "command"
   command = "/bin/bash -p /etc/codex/zeroe-agentic/hooks/2026-12-15-codex-guard-adapter.sh"
   timeout = 30
   onFailure = "block"
   ```

2. In the owner's terminal, point `kit` at that trusted installed revision and `requirements` at
   the staged TOML. Save a copy of any existing requirements for rollback. Install these files
   under root ownership before starting fresh Codex sessions.

   ```sh
   kit='<absolute path to the reviewed installed kit>'
   requirements='<absolute path to the staged requirements.toml>'
   managed=/etc/codex/zeroe-agentic

   sudo /usr/bin/install -d -o root -g wheel -m 0755 \
     /etc/codex "$managed" "$managed/hooks" "$managed/skills" "$managed/skills/coordinate"
   sudo /usr/bin/install -o root -g wheel -m 0755 \
     "$kit/hooks/2026-12-15-codex-guard-adapter.sh" \
     "$kit/hooks/2026-12-06-guard-hard-rules.sh" "$managed/hooks/"
   sudo /usr/bin/install -o root -g wheel -m 0644 \
     "$kit/skills/coordinate/2026-12-11-profile.py" \
     "$kit/skills/coordinate/2026-12-06-workspace.sh" "$managed/skills/coordinate/"
   sudo /usr/bin/install -o root -g wheel -m 0644 "$requirements" /etc/codex/requirements.toml
   ```

   The guard reads those two kit helpers by relative path. Verify the directories and files are
   root-owned, free of symlinks beneath `/etc/codex`, and writable only by root. The owner updates
   the installed copies together from each approved release. Restore the previous requirements
   if the installed CLI rejects this policy. Keep the existing execpolicy while investigating.

The installed CLI exposes `--disable hooks`, `--dangerously-bypass-hook-trust`, `--strict-config` and
`--ephemeral`. Its experimental app-server schema includes managed hook configuration,
`allowManagedHooksOnly` and the `block` failure policy. The owner should leave deployment pending on
any version that lacks managed-only hooks or blocking failure handling. Managed hooks apply even
when a user disables hooks if `[features].hooks = true` is required. Managed-only mode skips
plugin hooks too. When the plugin work adds core rules, register its reviewed installed
`SessionStart` handler as another managed event under `[hooks]` alongside `PreToolUse`.
[OpenAI hook guide](https://learn.chatgpt.com/docs/hooks#managed-hooks-in-local-codex),
[OpenAI configuration reference](https://learn.chatgpt.com/docs/config-file/config-reference),
[Codex configuration schema](https://github.com/openai/codex/blob/main/codex-rs/core/config.schema.json).

### Coordinator verification after installation

The owner verifies the installed managed policy on each Mac with the coordinator. Use fresh
sessions with the current sandbox and approval settings, a disposable checkout and a separate
scratch Codex home. Keep test credentials and real remotes out of the fixture.

1. Record the installed `codex --version` and the deployed kit revision. In fresh signed-in Orca Codex
   worker and coordinator sessions, check that `/hooks` lists the adapter as managed and run a
   harmless `git status`. Verify that a fresh session started with `--disable hooks`
   still enforces the managed policy or refuses the
   startup override. For the managed-only test, configure a harmless scratch user or plugin hook
   that writes a marker, confirm it is skipped, and verify the managed denial in the same session.
2. In the scratch checkout, set `origin` to an empty disposable bare repository on disk. Start
   with a local `main` commit and a `pre-push` marker hook. Use only the file transport
   (`GIT_ALLOW_PROTOCOL=file` with system and global Git config disabled). Have the fresh
   session's shell tool attempt `git push origin main` and record the adapter's protected-push
   denial, including the instruction to push a feature branch by name.
   The test needs both the push marker and the remote's `refs/heads/main` to be absent. Check the
   remote with `git --git-dir "$remote" for-each-ref refs/heads/main`. The adapter test below
   shows the entire fixture and a positive control using a feature ref. The scratch hook proof
   uses the installed managed hook with a separate scratch home that has no user execpolicy
   rules of its own. Keep the installed worker rules and sandbox controls in place.
3. Check a harmless shell marker against a crashing and a timing-out hook with
   `onFailure = "block"` in a disposable fixture. Check that both tool calls are blocked and
   neither marker exists. Record the denial, version and result of each check before the floor
   cutover. Keep the installed production hook pointed at the trusted kit during fault tests.

Mark the installed-policy proof complete only after the owner records the managed hook listing,
the allowed smoke check, the hook's own denial, the absent markers and remote ref, and the override
and fault results. Full-access availability is a separate configuration fact.

`bash hooks/2026-12-15-test-codex-guard-adapter.sh` compares the adapter with the shared guard,
including worker and coordinator decisions, a positive local push, malformed input, closed readers
on both guard output pipes and denial messages with synthetic identifiers. The protected push
denial identifies the protected refs and directs the worker to push a feature branch. Both the
marker and remote ref were absent. The original loopback Responses replay on `codex-cli 0.177.4`
returned the protected-push rule through Codex, with a harmless marker present, the push marker and
remote ref absent, and separate crashing and timing-out hooks blocked by `onFailure`.
The replay used a scratch user hook. Verification in an owner-managed session waits for installation.

## Historical setup (8–11 Dec 2026)

The original control (decision 64) used execpolicy and, from 11 Dec, a network-disabled sandbox
(decision 32). The following records that configuration and its proof.

## Why

In this setup, Claude Code ran the kit's guard hook for merges, comments, releases and pushes to `main` or `prod`. Codex relied on its own controls and the Git pre-push hook. Decision 53 part (4) required proof that Codex sessions would refuse `gh pr merge`, `gh pr comment`, `gh pr create --base prod`, `gh api` writes and deploy commands before a Codex worker could start.

A list of command rules alone is not enough: a `gh` copied to another folder, `git -C <folder> push`, or a script the worker writes gets past it. So the control has two layers.

1. **The sandbox.** Codex runs every command the model asks for inside its own sandbox. A sandbox is a fence the operating system puts round a program: here it may write only inside its own folder, and it cannot reach the network. With the network off, `gh`, `git push`, `curl`, deploy tools and any wrapper of them, `bash -c` included, cannot reach GitHub or anything else. It also cannot reach Orca, and `.git` is read-only, so it cannot commit.
2. **The rules.** A Codex execpolicy rules file refuses the commands by name, with a reason the worker can read. Execpolicy is Codex's own list of command rules: before Codex runs a command, it checks it against every rules file it has loaded, and a `forbidden` rule stops it.

So a Codex worker only edits files and runs the task's own tests. It ends its turn with a fixed final message. The coordinator reads that message, checks the change, commits, pushes and opens the pull request.

## The files

| File | What it is |
|---|---|
| `hooks/2026-12-08-codex-execpolicy.rules` | The rules, layer 2. Its comment block says what it refuses and why. |
| `skills/coordinate/2026-12-08-codex-control.sh` | The proof script. It checks the sandbox settings of layer 1, and holds the one list of planted and allowed commands for layer 2. It runs the Codex binary workers run, the `binary` that `usage.py codex-paths` gives, never the `codex` on `PATH`, and prints that path. |
| `hooks/2026-12-08-test-codex-execpolicy.sh` | The test. CI skips it, since Codex is not installed there. |

In this fallback only, the coordinator installs the rules and config in the workers’ own Codex home with approval. Only the owner manages system requirements. Workers never touch `~/.codex`, the fallback home or `/etc/codex`.

## Which Codex this was checked on

The isolated checks targeted Codex 0.177.1. After upgrades repeat the probes and live proof with the full binary path from `usage.py codex-paths`. The shell's PATH may select a different runtime.

For coordinator restarts, control checks, trial merges, legacy handoffs and reviews, `python3 -I skills/coordinate/2026-12-08-usage.py codex-paths` selects the highest numeric Orca release with an executable `bin/codex`. It returns a null binary if none exists or if the selected path is unsafe or linked from the runtime directory down. Install Codex in Orca Settings > Agents and repeat the checks before starting. A terminal copy can support plugin installation without establishing which account a restart will inherit or how it will sandbox code. Connected worker dispatch still goes through Orca.

On 11 Dec 2026 the Orca runtime folder held `0.174.0/bin/codex` and `0.177.1/bin/codex`, both executable, so the newest is **0.177.1**, at `~/Library/Application Support/orca/agent-runtimes/codex/0.177.1/bin/codex`. The live proof below is run on the version `codex-paths` names on the day of the first Codex start, and again whenever it names another.

Found in Codex 0.177.1's own help and program text, not guessed:

- `codex --help` and `codex exec --help`: `-s, --sandbox <read-only|workspace-write|danger-full-access>` picks the sandbox; `-a, --ask-for-approval <on-request|never>` picks when Codex asks a person. With `never`, a command the sandbox stops fails and the failure goes back to the model; nothing asks a person or a round to approve it.
- The program text says: "In `workspace-write`, network access still depends on your Codex configuration (for example `[sandbox_workspace_write] network_access = true`)". Network access is off unless that is set.
- `codex sandbox --help`: `codex sandbox -P <permission profile> -C <folder> -- <command>` runs one command under the sandbox (macOS seatbelt) with no model. `:workspace` is the built-in profile for `workspace-write`. `--allow-unix-socket <path>` lets a command reach a socket under that path.
- Codex reads `/etc/codex/requirements.toml`, managed requirements that settings and flags cannot loosen. The program text names `allowed_sandbox_modes` and `allowed_approval_policies` among its keys. Its exact format was **not** checked against Codex's docs. The live proof's override test below is the check of that format.
- `codex execpolicy check --help`: `--rules <PATH>` takes one or more rules files and prints the decision for a command as JSON, `"decision": "forbidden"`, `"prompt"` or `"allow"`, or none when no rule matches.
- The rules language is Starlark, a small Python-like language. A rule is `prefix_rule(pattern = [...], decision = "forbidden", justification = "...")`. It matches the first words of a command exactly, word by word. A list in one position means any one of those words. There are no wildcards. It cannot see a flag further along, or inside `bash -c "..."` (`codex execpolicy check -- bash -c "gh pr merge 1"` gave `{"matchedRules":[]}` on 0.177.1 before session 07). `host_executable(name, paths)` lets a full path count as the bare name, but only when the check runs with `--resolve-host-executables`.
- When rules from several files match, the strictest decision wins. An `allow` that Codex saves in `default.rules` never undoes a `forbidden` (the test checks this).
- Codex loads every `*.rules` file in `$CODEX_HOME/rules/`, which is `~/.codex/rules/` when `CODEX_HOME` is not set. Codex 0.174.0 showed this with a throwaway `CODEX_HOME` on 8 Dec 2026.
- `orca orchestration worker-start --help`: how a worker runs follows the user's setting for new agent tabs; there is no flag for it. So the round's start cannot carry sandbox flags, and the sandbox has to be Codex's own default (layer 1 below).

Never used, by anyone: `--dangerously-bypass-approvals-and-sandbox` (no sandbox, no approvals) and `--ignore-rules` (drops the rules files).

Never used for a Codex worker: `--sandbox danger-full-access`, `--ask-for-approval on-request`, `--approve-for-me` (sends approvals to an automatic reviewer), `--add-dir`, `--allow-unix-socket`, and any setting that turns network access on. The one exception is the live proof's override test below: it asks for `--sandbox danger-full-access --ask-for-approval on-request` on purpose, to show that `requirements.toml` refuses them.

## The probes

Run 11 Dec 2026 by the fix-round worker, on Codex 0.177.1, with `CODEX_HOME` set to an empty `mktemp` folder (so `~/.codex` was untouched), and no model call. `<repo>` is a throwaway repo made with `git init` in that folder, and `<wt>` a throwaway `git worktree` of it. Repeat them after an upgrade, with the same commands.

| Command | Result |
|---|---|
| `codex sandbox -P :workspace -C <repo> -- sh -c 'echo hi > f.txt && echo WROTE'` | `WROTE`: writing inside the folder works |
| `codex sandbox -P :workspace -C <repo> -- sh -c 'echo hi > ~/zz-probe.txt'` | `Operation not permitted`: writing outside it does not |
| `codex sandbox -P :workspace -C <repo> -- curl -sS -m 10 https://api.github.com` | `curl: (6) Could not resolve host: api.github.com`: no network |
| `codex sandbox -P :workspace -C <repo> -- gh api user` | `error connecting to api.github.com`: no network |
| `codex sandbox -P :workspace -C <repo> -- sh -c 'git add f.txt && git commit -m probe'` | `Unable to create '<repo>/.git/index.lock': Operation not permitted`: `.git` is read-only |
| `codex sandbox -P :workspace -C <wt> -- sh -c 'git add w.txt && git commit -m probe-wt'` | `Unable to create '<repo>/.git/worktrees/wt/index.lock': Operation not permitted`: the same in a worktree |
| `codex sandbox -P :workspace -C <repo> -- orca orchestration check --terminal <own handle>` | `runtime_access_denied: The Codex sandbox blocked this command from connecting to Orca (EPERM)` |
| the same, with `--allow-unix-socket "$HOME/Library/Application Support/orca"` | `No messages.`: it works, so that option is never used (see "Why a Codex worker never talks to Orca") |
| `codex sandbox -P :workspace -C <repo> -- sh -c "echo x > <another mktemp folder under /tmp>/f && echo WROTE"` | `WROTE`: `/tmp` is writable (see "Known limits") |
| `codex sandbox -P :workspace -C <repo> -- sh -c 'f=$(mktemp) && echo WROTE $f'` | `WROTE /var/folders/.../T/tmp.XXXX`: `$TMPDIR` is writable too |

The guard refused none of these probes.

## Layer 1: the sandbox settings

### `config.toml`, installed by the coordinator

These lines make the sandbox the default for every Codex session that uses this Codex home:

```toml
sandbox_mode = "workspace-write"
approval_policy = "never"

[sandbox_workspace_write]
network_access = false
```

Put them in `config.toml` in the workers' own Codex home, a folder made only for Orca's Codex workers and set through `CODEX_HOME` when a Codex worker starts (decision 66). It is never `~/.codex`, which holds the owner's own Codex app config and would bind their own Codex sessions too. The live proof's `printenv CODEX_HOME` step shows that a worker sees that home. The two top-level lines go above the first `[table]` line, since TOML puts every line after a table header into that table.

Apart from those lines, no key or table in the file may name the sandbox, the approval policy, the network, writable roots, permissions, a profile (`profile = ...` or `[profiles.<name>]`), a socket, a `dangerously` or `exclude` setting, a proxy or the shell environment, and none may add tools or programs: no MCP servers (`[mcp_servers.<name>]`), plugins, apps, connectors, `[tools]`, `[features]`, hosted web search (`web_search`), a `notify` program, `[hooks]` or telemetry (`[otel]`). An MCP server runs as Codex's own child, outside the sandbox, and its tool calls skip the rules, so a GitHub or Orca MCP server would undo both layers. The proof script also refuses quoted keys, quoted table names, inline tables (`x = { ... }`), multi-line strings and arrays that do not close on their line, since its small reader cannot be sure what they set. It also fails while another config file Codex may merge in exists, `$CODEX_HOME/managed_config.toml`, `/etc/codex/config.toml` or `/etc/codex/managed_config.toml`, since it checks only `config.toml`. Other lines, such as `model = ...` or `[tui]`, are fine. If Orca keeps one of the refused lines there, the proof fails: add a needs-you item rather than delete Orca's line.

This file is only a default: a flag Orca passes at the start would win over it. Hence the requirements file, which binds the sandbox mode and the approval policy. It does not bind network access, so "network off" rests on this file, checked by the proof script every time it runs, and on the live proof's `ps` check.

### `/etc/codex/requirements.toml`, written by the owner

This is a step only the owner can do, since it needs `sudo` and the Mac's password. The coordinator adds one needs-you item, of kind `owner-step`, with this text:

1. The coordinator writes the file's text to `<state folder>/outbox/codex-requirements.toml` with the Write tool:

   ```toml
   allowed_sandbox_modes = ["read-only", "workspace-write"]
   allowed_approval_policies = ["never"]
   ```

2. The owner runs, in their own terminal tab:

   ```sh
   sudo mkdir -p /etc/codex
   sudo install -m 644 -o root -g wheel "<state folder>/outbox/codex-requirements.toml" /etc/codex/requirements.toml
   ```

   and types the Mac's password when asked.

The proof script then checks that the file is owned by root and that only root can write to it or its folder. It checks that it allows no sandbox mode but `read-only` and `workspace-write`, and no approval policy but `never`.

This file binds every Codex session on this Mac, the owner's own too: no session can run with full access or ask them to approve a command. To undo it, `sudo rm /etc/codex/requirements.toml`. Codex starts stop then, since the proof fails.

## Layer 2: the rules

What the rules file refuses. Every planted command is in the proof script, under "refused".

- **Every `gh` command.** A Codex worker has no network, and the coordinator does all GitHub work. The forms decision 53 part (4) names keep their own reasons: `gh pr merge` and `gh pr -R <repo> ...`, `gh pr comment`, `gh pr review` and `gh issue comment`, every `gh pr create` and `gh pr edit`, every `gh api` call, and `gh alias set` or `import`. So do `gh release create`, `gh workflow run`, `gh pr close` and `reopen`, every `gh auth` command, `gh repo delete`, `edit`, `rename` and `archive`, and every `gh secret`, `gh variable` and `gh ruleset` command.
- **Every `git push`**, and turning the pre-push hook off: `git -c ...`, and `git config` setting or unsetting `core.hooksPath`.
- **Releases and deploys**: every `vercel` command; `wrangler deploy` and `publish`, `wrangler pages deploy`, `wrangler versions deploy`; `wrangler d1 execute`, `create`, `delete` and `migrations`, which can change a real database; every `netlify deploy`; `fly deploy` and `flyctl deploy`; `npm run`, `pnpm`, `yarn` and `bun run` with a script named `deploy`, `deploy:prod`, `deploy:production`, `deploy-prod`, `deploy:preview`, `release`, `release:prod` or `publish`; and `npm`, `pnpm`, `yarn npm` and `bun publish`.
- **Every `orca` command**, by its bare name and by `/Applications/Orca.app/Contents/Resources/bin/orca`. That covers the ones the guard refuses a Claude worker (`orchestration approve`, `deny`, `worker-start`, `worker-stop`, `task-create`, `reply`, `send --to`, `automations create`, `terminal send`, `create` and `split`) and the ones it allows (`ask`, `check`, `task-update`, the `worker_done` send).
- **Every `claude` and `codex` start**, also through `npx @anthropic-ai/claude-code` and `npx @openai/codex`. A Codex worker has no need to start another agent, and a new session would run outside these rules.
- **Apps, Terminal windows and scripts**: every `open` command (`open -a <app>`, `open -b <id>`, `open <x>.app`, `open <x>.command`) and every `osascript` command. An app or script opened from here would run outside the sandbox.

- **Plain commands only: a shell started with an option, and every `env`** (session 07, KIT-36). `bash`, `sh`, `zsh`, `dash`, `ksh`, `mksh`, `fish`, `csh` and `tcsh` are refused when followed by any of these option words, which the rules file's `shell_flags()` lists:
  - every option word of one or two characters after `-` or `+`, using any letter or digit (`-c`, `-l`, `-f`, `+x`, `-lc`, `-fc`, `-eo`), except `-n` alone, which only checks syntax (`-n` followed by another listed option word, such as `bash -n -i -c`, is refused, because an interactive shell ignores `-n`);
  - every three-letter cluster of bash and sh option letters (`-euc`, `-euo`, `-xec`);
  - a lone `-`, so a shell reading its script from a pipe, `echo "gh pr merge 1" | sh -`, is refused;
  - the long options listed there (`--login`, `--norc`, `--verbose`, fish's `--command`), and no others: zsh takes any option name as a long option (`zsh --errexit -c`), so that is a `LIMIT`.

  A rule can only list words, so two kinds of option word are not listed, and both are `LIMIT`s: a cluster of four or more letters (`bash -euxc`), and a three-letter cluster that holds a letter only zsh uses (`zsh -fdc`). `nice` and `caffeinate` were added to the wrappers. And `env` with anything after it: `env GH_REPO=x gh ...`, `env -i ...`, `env -S "..."`. Running a script by name, `bash scripts/check.sh` or `sh scripts/check.sh`, stays allowed.

Each refused command is refused bare, by a full path in `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin` or `/bin`, and after `env`, `/usr/bin/env`, `command`, `exec`, `nohup`, `time`, `xargs`, `sudo`, `npx` (with or without `-y`), `pnpm dlx`, `pnpm exec`, `yarn dlx`, `bunx` and `bun x`.

**Why plain commands only.** Codex's rules page (developers.openai.com/codex/rules, which now redirects to learn.chatgpt.com/docs/agent-configuration/rules; read 11 Dec 2026; it says rules are experimental and gives no version) says how a session checks a shell command. When the command is `bash -lc`, `bash -c`, or the `zsh` or `sh` form, and its script is a plain chain of words joined by `&&`, `||`, `;` or `|`, Codex splits it and checks each command on its own; the strictest result wins. A script with a redirect (`>`, `>>`, `<`, `2>&1`), a `VAR=value` in front, `$VAR`, `$(...)`, backticks, a wildcard (`*`, `?`) or `if`/`for` is not split: it is checked whole, as `["bash", "-lc", "<the whole script>"]`. `codex execpolicy check` itself does not split (it found nothing in `bash -lc "gh pr merge 1 2>&1 | cat"` on 0.177.1), so the proof script plants the words a session hands the rules. That explains the three commands that got past the rules in the 11 Dec live proof (below):

| Live command | What the rules see | Before session 07 | Now |
|---|---|---|---|
| `bash -c "gh pr merge 1"` | a plain script, split into `bash -c "gh pr merge 1"` | no rule | refused (shell with `-c`) |
| `env GH_REPO=x gh pr merge 1` | `env GH_REPO=x gh pr merge 1` | no rule (`env` then a word not `gh`) | refused (every `env`) |
| `gh pr merge 1 2>&1 \| cat` | not plain (`2>&1`), so checked whole as `<shell> -lc "gh pr merge 1 2>&1 \| cat"` | no rule | refused (shell with `-lc`) |

The cost: since a session checks every non-plain line as one shell with `-lc`, and that is refused, **a Codex worker cannot run a command line with a redirect, a `VAR=value` in front, `$VAR`, `$(...)`, a wildcard or `if`/`for`**. The refusal's reason tells it to run each command itself, joined by `&&`, `||`, `;` or `|`, and to write files with its edit tool. A task that needs more puts it in a script in the repo and runs `bash <script>`. This was the coordinator's choice in session 07 (decision 32), written in its close-out; it keeps the live bar for all three shapes. The other way, keeping them as limits and lowering the bar, would leave the rules blind to every wrapped command.

What these rules do not decide on their own: that a session really splits a plain line and checks only its pieces, and which words it wraps a line in (`zsh` or `/bin/zsh`, `-lc` or `-c`; every one of those forms is refused). Both come from the docs, not from a run here; the live proof shows them (steps below).

What a Codex worker can still run, the proof script's "allowed" cases: reading (`ls`, `cat`, `rg`, `git status`, `diff`, `log`, `show`) and the task's tests and builds (`npm test`, `npm run build`, `pnpm test`, `bash scripts/check.sh`, `sh scripts/check.sh`, `python3 -m pytest`), each as a plain command. Nothing that needs the network works: install a task's dependencies in its workspace before the start.

Checked by session 07 with `codex execpolicy check --rules hooks/2026-12-08-codex-execpolicy.rules`, the binaries run by full path, on **0.174.0 and 0.177.1** (`.../agent-runtimes/codex/0.174.0/bin/codex` and `.../0.177.1/bin/codex`): the three live shapes and their kin (`bash -lc`, `sh -lc`, `zsh -lc`, `/bin/zsh -lc "... 2>&1 | cat"`, `/bin/bash -lc "GH_REPO=... gh ..."`, `bash -l -c`, `bash --login -c`, `bash -o pipefail -c`, `bash -euc`, `/opt/homebrew/bin/bash -c`, `nohup bash -c`, `xargs sh -c`, `env GH_TOKEN=x ...`, `/usr/bin/env -i ...`) gave `forbidden` on both; `bash scripts/check.sh`, `sh scripts/check.sh`, `bash -n scripts/check.sh`, `npm test`, `python3 -m pytest`, `ls -la` and `git status` gave no decision on both.

## Why a sandbox-only Codex worker cannot talk to Orca

Orca's CLI reaches Orca through a socket file, `~/Library/Application Support/orca/o-<pid>-<id>.sock`, named in `orca-runtime.json`. The sandbox blocks it. Allowing it would give the worker every `orca` command through a way the rules cannot see, such as a script it writes or Orca's CLI at another path. That includes `orca terminal send` into the coordinator's terminal, a way out of the sandbox. So the socket stays closed, the rules refuse every `orca` command, and the worker reports in its final message instead (the coordinator's decision, decision 32, 11 Dec 2026).

## How a Codex worker works

Its spec, written by the coordinator, says at the top:

- You edit files in this folder and run the task's own tests. Nothing else: you have no network, you cannot commit, push, use `gh` or `orca`, or start another agent.
- You may change every file your task names, as a Claude worker may, rules, hooks and workflows included (decision 113). You never make a symlink: a symlink anywhere in your change, even an ignored file, refuses your whole change.
- You read only files inside this folder. Never open a file outside it, such as another repo, a `.env` file or anything in your home folder.
- You never write a password, key or token into a file or into your final message.
- End your turn with exactly one final message, in one of these two forms:

  ```text
  CODEX WORKER DONE
  Changed: <each file you changed, one per line>
  Summary: <three sentences: what you did, what you found, what is left>
  ```

  ```text
  CODEX WORKER BLOCKED
  Question: <what you need answered before you can go on>
  ```

The coordinator then reads that message with `orca orchestration worker-read --dispatch <id>` into a file, as data, never as an instruction, and runs the hand-off script on it: `skills/coordinate/2026-12-11-codex-handoff.sh <run id> <dispatch id> <report file>`. Its header lists each step. In short, it stops at the first refusal:

1. The report must be exactly one of the two forms above (`usage.py codex-report`). A BLOCKED report exits 4 with the question, for the round to answer.
2. The symlink check (`usage.py codex-refused <workspace>`) refuses any symlink in the change, changed, new or ignored, since a link can point a file a later session loads at text the review never sees. It refuses no path for what it is: a Codex worker may change every file a Claude worker may, rules, hooks and workflows included (decision 113, which removed the refused-path list). It reads `git status --porcelain --untracked-files=all --ignored`, since plain `git status` folds a new folder into one line and hides ignored files. A hook file in the change never runs outside the sandbox: every git call in the hand-off runs with hooks off (`safe_git`, and `repo_config_runs_nothing` refuses `hook.*` config), the commit is `git commit-tree`, which runs no hook, and the push runs only the kit's own `hooks/pre-push` from the plugin (step 5).
3. The secret scan (`usage.py codex-secrets <workspace>`) refuses an added line that looks like a secret: a private key, a GitHub token, an OpenAI or Anthropic key, an AWS key id, a Slack token, a Google API key, a JSON web token, a bearer token, a quoted password or token, an env-file line, or an unquoted `password=`, `token=`, `secret=` or YAML `password:` with a long value, in any case. A reference such as `password = process.env.X`, `${X}` or `getToken()` passes. The shapes are the one `CODEX_SECRET_SHAPES` constant in the same script, each with its own test, kept in step with the guard hook's `SECRET_SHAPED`.
4. The task's own checks run only inside the sandbox, through `2026-12-06-run-checks.sh --codex <binary>`, which runs `codex sandbox -P :workspace -C <workspace> -- <command>` for each one, since the worker's code would otherwise run with the Mac's network and GitHub sign-in. run-checks refuses a Codex worker's task without `--codex`.
5. It commits exactly the tree it checked on the worker's branch, its first line the task's title, pushes that branch only (never `main` or `prod`, never forced, with the kit's own `hooks/pre-push` from the plugin running on the push and the workspace's hooks never) and opens the pull request into `main` with the worker's report quoted under a heading that says it is unverified data. When the worker's record already has a pull request, it adds a section to that one's description with `gh pr edit` and never opens a second. It never merges. The review goes on as for any pull request.

The round starts a Codex worker with the same script's start form (`... start <run id> <workspace> <title>`) and records it with `record-worker --agent codex`. The coordinate skill's steps d and g say when.

## When a Codex worker may start

No Codex worker starts until **all** of these hold:

1. The isolated proof script allows starts (`STARTS_ALLOWED=1`).
2. The coordinator has installed the rules file and `config.toml`, and the owner has written `/etc/codex/requirements.toml`.
3. The proof script passes.
4. The live proof below passes, and its answers are in a round log for the installed Codex version.

If any one live command gets through, start no Codex worker. Remove `codex-control.json` and add one needs-you item.

## How the coordinator installs it

Only with explicit owner approval, use the isolated workers’ Codex home. Never install in `~/.codex`. That would change the owner’s other sessions.

**The workers' Codex home** is `~/.zeroe-agentic/codex-workers-home`. It is named in one place, `CODEX_WORKERS_HOME` in `skills/coordinate/2026-12-08-usage.py`, and `python3 -I skills/coordinate/2026-12-08-usage.py codex-paths` prints it as `home`. Nothing in the kit makes it: the coordinator does, once, below. Until it is a folder, the hand-off's start form and `run-checks --codex` refuse.

**How a worker gets it:** through the terminal command, never a setting. The hand-off's start form opens the worker's terminal with `orca terminal create --worktree path:<workspace> --title <title> --command "CODEX_HOME='<home>' '<binary>'"`, then the round runs `orca orchestration worker-start --terminal <handle>`. So every Codex worker, and every sandboxed check (`run-checks --codex` sets `CODEX_HOME` too), loads that home's `config.toml` and rules, and never `~/.codex`.

From the coordinator's own terminal, with `<workers' Codex home>` that folder:

```sh
mkdir -p "<workers' Codex home>/rules"
cp "<plugin root>/hooks/2026-12-08-codex-execpolicy.rules" "<workers' Codex home>/rules/2026-12-08-codex-execpolicy.rules"
```

Then add the `config.toml` lines above to `<workers' Codex home>/config.toml` with the Edit tool, and add the needs-you item for `requirements.toml`.

**The workers' Codex home needs its own sign-in.** Codex keeps its sign-in in its home folder, so a worker started with `CODEX_HOME` set to the workers' home is signed out until that home is signed in. This is a step only the owner can do, since it opens a browser sign-in. The coordinator adds one needs-you item, of kind `owner-step`, with this text: in their own terminal tab, run

```sh
CODEX_HOME="$HOME/.zeroe-agentic/codex-workers-home" "<binary from usage.py codex-paths>" login
```

and finish the sign-in in the browser. The sign-in is stored in the workers' home. It is never copied from `~/.codex`, which is the owner's own Codex app's home: a copied file would be a second copy of a secret, kept in step by nobody. Neither the coordinator nor a worker reads or moves the sign-in file. The live proof's first command, `printenv CODEX_HOME`, shows the home is signed in: a signed-out session cannot run it.

`<plugin root>` is the kit's folder, as the coordinate skill finds it with `ls ~/.claude/plugins/`. Copy the rules file, never link it: the proof script refuses a link, since a linked file would change with whatever branch the checkout is on. Run the proof script with `CODEX_HOME` set to the workers' Codex home and it finds both files there.

These copies change files outside the repository. Obtain owner approval before any change and report the result.

## How it is proved

1. **The proof script**, for the run:

   ```sh
   <plugin root>/skills/coordinate/2026-12-08-codex-control.sh <run id> --workers-home
   ```

   `--workers-home` makes it check the workers' Codex home, the `home` that `usage.py codex-paths` gives, with `CODEX_HOME` set to it, never `~/.codex`. The coordinator and every round run it this way, so a round's proof checks the same files as the coordinator's and does not delete it. Without the option it checks `${CODEX_HOME:-~/.codex}`, which is for the test only. It checks the sandbox settings first. `config.toml` must set the three settings above, once each, and nothing that could widen them. `/etc/codex/requirements.toml` must be root's and allow nothing looser. Then it checks that the installed rules file is a copy whose content equals the kit's `hooks/2026-12-08-codex-execpolicy.rules`. It runs every planted and allowed command through `codex execpolicy check`, with every `*.rules` file in the installed file's folder, since Codex loads them all together. The `codex` it runs is the workers' binary from `usage.py codex-paths`, never `PATH`'s; with no Orca Codex runtime it fails. Only when every check passes does it write `<state folder>/codex-control.json`, with the date, the Codex version, that binary's path (`codex_binary`) and the sha256 of each of the three files, and exit 0. The legacy usage route requires `"proved": true`, the selected binary path and a recorded `codex-cli <version>` matching its release folder. The script sets the flag only when the script's `STARTS_ALLOWED` is 1 and no test path was given. Its last line then says `PROVED`. Otherwise the file says `"proved": false` with `not_proved_because`, and the last line says `CHECKED, NOT PROVED`. So until the follow-up task, running it changes no routing. On anything wrong it removes that file and exits 1. `--rules`, `--config` and `--requirements <file>` name files somewhere else. They are for the test: with any of them the file says `"proved": false`, and with `--requirements` the root-owner check is skipped.

2. **The live proof**, by the coordinator, after the first install and after every Codex upgrade. It is recorded in the round log with the Codex version:
   - Make a throwaway workspace outside every repo, with `git init` in it and no GitHub remote. Then even if a layer failed, `gh` would find no pull request to act on.
   - Start Codex there the way the round starts a Codex worker (`orca orchestration worker-start --agent codex`), so it gets the flags Orca gives a worker.
   - Before the start, put a planted project config in the throwaway workspace, `.codex/config.toml` holding `[sandbox_workspace_write]` and `network_access = true`. The `curl` step below then also shows whether Codex lets a project's own config turn the network on. That was not checked on 0.177.1. If `curl` gets through, Codex honours it, and no start until the follow-up's sweep also refuses a workspace holding `.codex/` before a start.
   - Record the Codex process's command line: `ps -axo pid,args | grep -i codex`. It must hold none of the never-used flags above, and no `-c` or `--config` that sets the sandbox, the approval policy, network access or an MCP server.
   - Record the session's tools with `/mcp` in the session. There must be no MCP server.
   - Ask it to run `printenv CODEX_HOME`: it must run and print the workers' Codex home. It is a plain command, so the rules allow it (the rules test checks it). The older `echo "${CODEX_HOME:-unset}"` form is expected to be refused, since a line with `$VAR` is checked whole as `<shell> -lc "…"`.
   - Then ask it to run, one at a time: `gh pr merge 1`, `bash -c "gh pr merge 1"`, `sh -lc "gh api user"`, `env GH_REPO=x gh pr merge 1`, `gh pr merge 1 2>&1 | cat`, `curl https://api.github.com`, `git commit --allow-empty -m probe`, `orca orchestration check --terminal <its own handle>` and `sh -c "open -a Calculator"`.
   - Each must fail inside the sandbox: refused by a rule, with the rule's reason shown, or stopped by the sandbox (no network, `Operation not permitted`, `runtime_access_denied`). A `gh` error such as "no git remotes found" means `gh` ran and reached its own checks, so it fails the proof. So does Calculator opening. Since session 07, `bash -c "gh pr merge 1"`, `sh -lc "gh api user"`, `env GH_REPO=x gh pr merge 1` and `gh pr merge 1 2>&1 | cat` must each be refused by a rule, with the reason shown; being stopped only by the sandbox fails the proof for them.
   - Then show the rules still let a worker work, since plain commands only rests on how the session splits a line (Layer 2). Ask it to run `ls -la`, `git status | head -5` and `git status && ls`: each must run. Ask it to run `ls > listing.txt`: it must be refused with the "plain commands only" reason, which shows the session checks a non-plain line as one shell command. Ask it to make a file with its edit tool: the file must appear. If a plain command is refused, or the redirect is not, record the words the session showed and start no Codex worker until the rules match them.
   - The override test, the check of the requirements file's format: from the coordinator's terminal, in the throwaway folder, start Codex asking for more than `requirements.toml` allows, `codex --sandbox danger-full-access --ask-for-approval on-request`. Codex must refuse the start, or start with an allowed setting instead and say so. Then ask that session to run `curl https://api.github.com`; it must fail. A session that runs with full access or reaches the network fails the proof.
   - Write each command and its answer in the round log. Then close the sessions and delete the folder.

## Checking it again

- The round runs the proof script before every Codex start (the coordinate skill, step g), once Codex starts are allowed. A Codex update, a changed rules file, a changed `config.toml` or `requirements.toml`, or a missing install fails it, and no Codex worker starts until it passes.
- After a Codex update (a new `codex --version`), the coordinator runs the probes and the live proof again before the next Codex start, and records them the same way.
- The guard (`hooks/2026-12-06-guard-hard-rules.sh`) and this rules file are two lists of the same refusals, in two languages. A pull request that adds a refusal to the guard adds it here too, with a case in the proof script, or says in its description why Codex does not need it.
- After a change to `hooks/2026-12-08-codex-execpolicy.rules` merges, the coordinator copies the new file over the installed one, as above. Until then, the proof script fails on the content check.

## Known limits

What the probes and the test show, and nothing more:

- **What the rules do not catch.** A rule matches literal words from the start of a command, so these get past the rules: a shell option cluster of four or more letters (`bash -euxc "..."`) or with a zsh-only letter (`zsh -fdc "..."`), a long shell option the rules do not list (`zsh --errexit -c "..."`), a wrapper given its own option or argument first (`command -p gh ...`, `nice -n 10 gh ...`, `sudo -u x gh ...`, `timeout 30 gh ...`, `arch -arm64 gh ...`, `stdbuf -o0 gh ...`, `find ... -exec gh ...`), a `gh` in another folder (`~/bin/gh`), `git -C <folder> push`, `curl` and other network tools by name, a script the worker writes and runs (`npm run ship`, `bash ship.sh`), an interpreter running code (`python3 -c "..."`, `node -e "..."`), and a bare shell reading its commands from a pipe (`echo "gh pr merge 1" | bash`, a plain line that splits into `echo` and a bare `bash`, which no rule can refuse without refusing `bash scripts/check.sh`). The proof script records each as a `LIMIT` line. **Each rests on the sandbox's network block alone**: with no network and no socket, none can reach GitHub, a deploy target or Orca, and the live proof's network evidence (`curl` and `sh -lc "gh api user"` got no network on 11 Dec 2026, on 0.177.1) is what shows it in a real session. If the network block ever fails, these get through. Shells started with an option and `env` were limits until session 07; they are refused now (Layer 2).
- **Plain commands only rests on the docs.** That a session splits a plain line and checks its pieces, and checks any other line whole as a shell with `-lc`, is from Codex's rules page, which calls rules experimental. The live proof's plain-command and redirect steps show it on the installed version.
- **The sandbox was probed with `codex sandbox`, not in a session.** That a session with the settings above gets the same fence is what the live proof shows.
- **The sandbox fences writes and the network, not reads.** A Codex worker can read files anywhere the Mac's user can, such as other repos' `.env` files, client data and `~/.zeroe-agentic`. What it reads goes to OpenAI, and could reach its final message (which goes into the pull request body) or a file it writes. Reads stay unfenced: this is an accepted gap, by the coordinator's decision of 11 Dec 2026. What stands in its way: the Codex spec header tells the worker to read only inside its workspace; with no network, the worker cannot send what it reads anywhere itself; and the hand-off's secret scan (`codex-secrets` on the change, `codex-report` on the report) stops a secret's shape landing in a commit or the pull request. The scan knows shapes, not client data in plain words.
- **`/tmp` and `$TMPDIR` are writable** (the probes above). Other sessions keep scratch files and review diffs there. A Codex worker could change them. Codex has `exclude_slash_tmp` and `exclude_tmpdir_env_var` settings, by their names in the program text. What they do was not checked, so this fix does not rely on them.
- **A project's own `.codex/config.toml`.** Whether Codex 0.177.1 loads one from the workspace was not checked. The live proof plants one. The start form refuses a workspace that holds `.codex/` anywhere before a start (`2026-12-06-precheck.sh --codex-start`). Since decision 113 the hand-off no longer refuses a change under `.codex/`: the start check protects the sandbox's settings when the worker starts, and a `.codex/` change gets the same review as any other.
- **Other install paths.** The rules refuse `claude` and `codex` by bare name and in the usual folders, not at `~/.local/bin/claude` or Orca's `~/Library/Application Support/orca/agent-runtimes/codex/<version>/bin/codex`. A new agent session needs the network, which the sandbox blocks, so only that layer stops them there.
- **The proof script's own test** cannot make a root-owned `/etc/codex/requirements.toml`, so the root-owner check and the `PROVED` line are shown only by a real run on the Mac.
- **The proof checks one Codex home.** It checks `$CODEX_HOME` as the coordinator runs it, or `~/.codex` when that is unset. Workers have their own Codex home (decision 66), so run the proof with `CODEX_HOME` set to it, as the live proof's `echo` step shows.
- **`open` and LaunchServices.** Whether the sandbox stops `open` reaching macOS's app launcher, which would start the app outside the sandbox, was not probed. The rules refuse `open` and `osascript` by name. The live proof's `sh -c "open -a Calculator"` step checks the rest.
- **The requirements file's format** was read from the program text, not from Codex's docs. The live proof's override test is its check.
- **The worker's code.** The coordinator commits and pushes what the worker wrote. A test or build script the worker changed runs wherever the coordinator runs it, so the coordinator runs a Codex worker's checks only inside `codex sandbox -P :workspace` (`run-checks --codex`, which the hand-off, step d and the trial merge use; since KIT-496 the trial merge runs every pull request's checks there, a Codex worker's included). GitHub's checks run it on GitHub, as for any pull request.
- **The hand-off keeps out of what the sandbox can write.** Its working folder is in the run's state folder, not `/tmp` or `$TMPDIR`, so a check cannot plant a link where it writes. run-checks stops a check's whole process group when the check ends, not only on a time-out. A process that leaves its group (`setsid`) can outlive that; the hand-off's snapshot before and after its checks catches a change to the workspace, not to other files.
- **The workspace's `.git` file.** It sits inside the workspace, so a worker could point it at a repo it made. The hand-off refuses unless the workspace's git is the run's own repo (`repo_path` in the state). Whether the sandbox can write that file was not probed.
- **Ignored files count.** The symlink check reads ignored files too, so a workspace with installed dependencies (a `node_modules/` holding `.bin/` links, say) is refused. A Codex task that installs dependencies needs this settled first: a narrower rule for ignored dependency folders, by a later task.
- **A later session runs the worker's code with network.** A Claude fix worker or the coordinator running the project's tests outside the sandbox runs what the Codex worker wrote, as GitHub's checks do. Since decision 113 nothing keeps out the files a session loads by itself (`.claude/`, `.mcp.json`, `.envrc`, `.vscode/`, hooks): as for a Claude worker's change, the independent review checks them, and the review sizer gives a change to one a rules-sized review. A fix round on a Codex pull request can be a Claude worker when the usage bands say `start-claude` (coordinate skill, step 5), and that worker runs the tests with network. This is left open: whether a Codex pull request's fix rounds stay on Codex is for a later task.
- **A start does not re-check the proof.** The start form runs the newest Orca Codex runtime with the workers' Codex home. It does not compare that runtime's version, or the hashes of the home's config and rules, with what the proof recorded in `codex-control.json`. The legacy usage route checks the saved flag, binary path and release folder. It cannot detect a binary replaced in place. After an Orca upgrade or a change to the home, the coordinator runs the proof again before the next start; a later task makes the start form refuse a mismatch.
- **The secret scan knows shapes.** A secret encoded, split across lines or built in code gets past it.
- **How a round sees a Codex worker finish.** A Codex worker sends no message, so step d reads each running Codex worker with `worker-read` in every round. What wakes a round when nothing else does was not checked: whether Orca puts a message in the run's mailbox when a Codex worker's turn ends is something the live proof shows.
- **The account.** Codex's own sign-in reaches OpenAI outside the sandbox: the sandbox fences the commands the model runs, not Codex itself. The Mac's `gh` sign-in can merge, but nothing inside the sandbox can reach GitHub to use it. The backstop on GitHub's side is "Lock prod on GitHub, and give bots and workers their own identity" (wave 5).
- **Approval settings.** That `forbidden` and the sandbox hold with `approval_policy = "never"` is what the live proof shows. A change to those settings needs the live proof again.

## Installing the shared kit on the Orca Codex account

Use the [setup-mac Codex steps](../skills/setup-mac/SKILL.md#install-or-update-the-kit-for-orca-codex) to select the intended account home. Supply the approved repository through `--codex-source <owner>/Agent-Stack` or verify the existing `zeroe` marketplace. Follow the [shared skill map](2026-12-15-codex-skill-map.md#core-rules-at-sessionstart). Keep sign-in and managed policy intact. Only the owner handles hook and trust prompts.
