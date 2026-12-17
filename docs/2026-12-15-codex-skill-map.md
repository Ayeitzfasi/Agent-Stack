# Codex skill map

Codex CLI 0.177.4 installed `zeroe-agentic@zeroe` from the kit's existing `.claude-plugin/marketplace.json` and `.claude-plugin/plugin.json`. The installed plugin exposes the same 24 `skills/*/SKILL.md` files as Claude Code. [OpenAI plugin packaging](https://developers.openai.com/plugins/build/plugins)

## Project rules

The kit and starter project each have an `AGENTS.md` that tells Codex to read the sibling `CLAUDE.md` before working. Codex loads at most one project instruction file per directory. It checks `AGENTS.override.md`, `AGENTS.md` and then the configured fallback names, in that order. A checkout with the pointer relies on reading the file it names. For a checkout without either `AGENTS` file in the same directory, the installer should set this top-level key in the selected Orca Codex home's `config.toml`.

```toml
project_doc_fallback_filenames = ["CLAUDE.md"]
```

Codex defaults `project_doc_max_bytes` to 32 KiB for project instructions. Check the instruction chain against this limit if the documents grow. Start a new session after changing instructions. [OpenAI project instructions](https://learn.chatgpt.com/docs/agent-configuration/agents-md)

## Shared rules in Codex and Claude Code

Decision 115 retires the kit's PreToolUse registration. Leave existing managed settings alone. Keep the guard and adapter available for rollback. Codex reads `AGENTS.md` and follows the linked `CLAUDE.md`.

Codex may skip a bundled hook pending approval. The shared instructions remain available through `AGENTS.md`. [OpenAI hook trust](https://learn.chatgpt.com/docs/hooks#review-and-trust-hooks)

## Core rules at SessionStart

- **Plugin compatibility probe.** In a disposable workspace with plugin hooks allowed, the enabled plugin discovers `hooks/hooks.json`. Inspect and review the definitions in `/hooks`. Codex provides `CLAUDE_PLUGIN_ROOT` to plugin hook commands. The shared commands quote their script paths so homes containing spaces work on both runtimes. [Codex hooks](https://learn.chatgpt.com/docs/hooks#plugin-bundled-hooks), [Claude Code hook quoting](https://code.claude.com/docs/en/plugins/manifest-reference#quoting-and-path-separators)
- **Managed hooks only.** Codex may skip plugin hooks. Existing managed settings are separate from the kit. Leave them unchanged. Where SessionStart runs, the hook supplies the rules as `hookSpecificOutput.additionalContext`.

## Working with a shared skill

| In a Claude Code skill | In Codex |
| --- | --- |
| `Bash`, Read, Grep, Glob | Use the shell tool with the task checkout as its working directory. Use `rg` and `rg --files` to find text and paths. The Codex shell tool appears to the managed `PreToolUse` hook as `Bash`. |
| Write and Edit | Use `apply_patch` for file changes. |
| `/zeroe-agentic:zeroe-ledger open`, or another kit skill call | Use `/skills` or `$` to select the namespaced skill. For example, use `$zeroe-agentic:zeroe-ledger open`. In a dispatched task, read and follow the installed `SKILL.md` if the skill body was not provided. [OpenAI skill invocation](https://learn.chatgpt.com/docs/build-skills) |
| `${CLAUDE_PLUGIN_ROOT}` in skill Markdown | Codex exposes the skill's installed path and leaves the variable in the Markdown literal. Resolve bundled helpers from that path. The plugin root is above `skills/<name>/SKILL.md`. When working on the kit itself, use the files in the task checkout. |
| `Agent` and the four reviewer definitions in `agents/` | A Codex worker runs its own reviews before the pull request through `skills/coordinate/2026-12-15-codex-reviewer.sh`, one background job per reviewer, as the worker rules' "Reviews before the pull request" says. That adapter starts a separate read-only Codex with no shell, which reads only the pinned commit and the listed files. Codex's own subagents take the parent's sandbox and approval settings, so under a full-access worker they are not read-only and are not used as reviewers ([OpenAI subagents](https://learn.chatgpt.com/docs/agent-configuration/subagents)). One tiny review proved it from a full-access Codex session on 18 Dec 2026 (Codex CLI 0.178.0). More reviews are available when the owner or coordinator asks. A review never authorizes a merge. Both clients require green CI on the exact head. In a repo with a coordinator run, the coordinator also runs merge-check. Without a run, hands-on sessions follow core rule 8. |
| `AskUserQuestion` in an interactive workflow, or an Orca action | In an Orca dispatch, use the dispatch's `orca orchestration` commands. Use `ask` for a blocking question, `task-update` for allowed progress, and `worker_done` once when done. The coordinator owns dispatch, review comments and merge. |

All 24 kit skills appeared in the installed inventory. Discovery does not verify the workflows that depend on another runtime or service.

- `zeroe-ledger` and other skills that name `${CLAUDE_PLUGIN_ROOT}` or a Claude cache use the installed skill path in Codex. The replay reached the `zeroe-ledger` instructions and showed the literal variable.
- `coordinate` and `fix-dispatch` use Orca dispatch. The successor binds before either client starts. `restore-sessions` and `usage-report` depend on the session register or Claude telemetry. Codex coordinator workflows, restart accounting and usage picking need separate verification.
- `setup-mac` and `zeroe-start` describe the Claude-based installation and onboarding. The Codex installer and usage picker are later work. gstack and connector-backed steps use separately provided skills or tools. Their availability and execution were outside the probe.

## Verification on the installed CLI

The scratch tests used a temporary `CODEX_HOME`, dummy project rules and a loopback Responses replay. The first request showed what Codex handed to the endpoint. The pointer test scripted a shell read to show the file contents arriving on the next request.

| Command or request | Result |
| --- | --- |
| `codex plugin marketplace add <checkout>` and `codex plugin marketplace list` | Added and found `zeroe` via the shared marketplace. |
| `codex plugin add zeroe-agentic@zeroe` and `codex plugin list --marketplace zeroe --json` | `zeroe-agentic@zeroe` installed and enabled in the `local` cache. |
| `codex app-server` with `plugin/read`, `skills/list` and `hooks/list` | Both skill inventories matched all 24 kit skills. `hooks/list` found six plugin handlers and reported the existing SessionEnd timeout clamp to three seconds. |
| `codex debug prompt-input` with and without `project_doc_fallback_filenames` | A fallback-only fixture supplied `CLAUDE.md` only when configured. With either kit pointer, the first input contained the `AGENTS.md` pointer and omitted the sibling file contents. |
| `codex exec --ephemeral --json` against loopback | The initial request included the fallback rules in the fallback fixture. A scripted `cat CLAUDE.md` put the rules in the next request for both pointer fixtures. With a space in `CODEX_HOME`, the old unquoted commands lost the core rules and the Bash guard blocked the read after failing to run. With the quoted commands, hook trust permitted one full copy of the core rules and the read ran. The untrusted run supplied zero copies. An explicit Ledger mention included the installed skill body. |
| `codex exec --ephemeral --json` with a scratch inline `hooks.SessionStart` and the plugin disabled | The absolute-path command supplied one full copy of the same rules. With the inline registration absent, the replay supplied zero copies. This exercises the command and its output. |

The CLI schema exposed `allowManagedHooksOnly` and managed `SessionStart`. Schema support alone does not prove enforcement. For an existing managed installation, use `configRequirements/read` and `hooks/list` on the intended account. Verify the project and startup rules in a fresh safe fixture for each route. The [installation checks](../KIT_OPEN_ITEMS.md#before-the-first-release) cover signed-in behaviour. Leave existing managed settings in place. [OpenAI App Server](https://learn.chatgpt.com/docs/app-server)
