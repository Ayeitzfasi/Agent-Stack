# Check one completed Codex turn offline

Use this check for the [package with zero Codex hooks](2026-12-17-codex-package.md). The [older Stop check](2026-12-17-stop-hook-trust.md) expects four kit hooks. Neither check installs anything.

From a trusted checkout of the revision under test, run the synthetic tests with Python 3.9 or later.

```sh
bash tests/codex-turn/test-turn.sh
```

To check an **already sanitized** projection from a trusted local host, supply one UTF-8 JSON object on standard input. Keep it private and outside Git.

```sh
python3 -I -B tests/codex-turn/2026-12-17-check-turn.py < "$SANITIZED_CAPTURE"
```

Exit 0 means the supplied observations agree for one turn. Exit 1 means **unverified**. Pause validation on missing data, drift or failure. Never use the result to grant approval, change hooks or reset a chat.

## What the owner can establish

The 0.178.0 app-server client that owns the loaded thread can observe live notifications and request inventories. There is no verified owner-facing export of this complete evidence from an existing Orca Home. A separate CLI or app-server process cannot attest to the original loaded thread, account continuity or missed events. A completed turn in history cannot establish all hook starts. If the owning client cannot provide a sanitized complete projection, **stop at unverified**. Do not request logs, copy transcripts, attach another client or start a turn for this test.

For an authorized observation, the owning host would need to do all of the following locally.

1. Bind the intended account, server instance, directory, independently verified package root and thread. Establish the expected unrelated hook inventory independently of the two samples. Determine the expected run counts from the applicable triggers and policy independently of the observed successes. If either is uncertain, stop.
2. Before the turn, get `plugin/list` and `skills/list` for that directory (force a fresh skills scan), plus two separate `hooks/list` responses, by directory and by loaded thread. Require successful, complete results. A listing [can initialize a legacy baseline](2026-12-17-stop-runtime.md), so leave collection to the authorized host.
3. Observe one normal turn from before dispatch through completion and the second inventory. Bind its ID from the start response. Preserve ordered turn boundaries and **every** hook start and completion. Check diagnostic channels for errors, review or approval warnings, disconnects, suppression, drops and late events. Fail closed on ambiguity, including unassigned events. Repeat both inventory views and catalogs on the same connection. Keep fresh chat and independently confirmed cold resume observations separate.
4. Reduce in memory as below. Keep all identifying values local. Never supply raw messages, commands, hashes, credentials, user paths or IDs. Share only the outcome. Repeat independently for each account and machine.

## Evidence contract

The [synthetic fixture](../../tests/codex-turn/2026-12-17-test-turn.py) is a complete worked example. Field names in the projections follow the 0.178.0 schemas generated offline with `codex app-server generate-json-schema --experimental`, specifically `PluginListResponse`, `SkillsListResponse`, `HooksListParams`, `HooksListResponse`, `TurnStartedNotification`, `TurnCompletedNotification`, `HookStartedNotification` and `HookCompletedNotification`. These reduced records omit content and unrelated notification types. Unknown fields, duplicate keys, mixed turns and input over 256 KiB fail.

The wrapper is a local convention. Each alias uses the indicated prefix plus a positive decimal integer of up to six digits without leading zeroes. Use one consistent, collision-free mapping per kind across the whole capture. Preserve nulls, booleans and array multiplicity. Supply empty diagnostic arrays only when checked and empty. Replace each diagnostic with an empty object if present, which will cause rejection.

| Wrapper field | Required evidence |
|---|---|
| `context` | Target `account` (a), `server` (s), `cwd` (/work), `root` (/kit), `threadId` (t), `turnId` (u). Bind the turn to the preflight retrospectively. |
| `baseline`, `expected` | Complete reference list of unrelated host hooks for this context, and a nonempty list of expected hook key aliases, once per expected invocation. Include every enabled unconditional Stop and UserPromptSubmit. |
| `before`, `after` | Each has its independently bound `context`, `plugins`, `skills`, `fresh` and `loaded`. |
| `stream` | Independently bound `context`, host attestation `complete: true`, `reviewErrors: []`, independently counted number of projected notifications in `count`, and ordered `events`. Never fill gaps or derive completeness from a quiet screen. |

### Catalogs and inventories

- `plugins` keeps `marketplaceLoadErrors` and `marketplaces` with the one matching marketplace `name` and its matching `plugins` entries. Keep `id`, `name`, `enabled`, `installed`, `availability` (AVAILABLE) and `disabledReason` (null). Require exactly one installed, enabled `zeroe-agentic@zeroe` in `zeroe`. Include duplicates and reject conflicts, unavailable sources or ambiguous ownership before projecting.
- `skills` is the sole matching data row with `cwd`, `errors` and `skills`. Keep every kit candidate's `name`, `enabled`, `pluginId` and `path`. Replace only the verified package root with its alias. Require exactly the checkout's qualified names and relative skill paths. Include conflicting namespace, root or plugin matches.
- `fresh` and `loaded` each pair request `params` (respectively `cwds` with one directory, or `threadId` alone) with the sole returned `row` containing `cwd`, `errors`, `warnings` and **all** `hooks`. Never filter out a kit entry, including a disabled one.
- Preserve the command hook fields shown in the fixture. Alias `key` (k), `command` (c), `currentHash` (h), `sourcePath` (/host), non-null `matcher` (m) and non-null `environmentId` (e). Only use host aliases after verifying unrelated paths and commands. Reject any kit reference. Preserve `displayOrder` exactly. All four inventories must match the baseline including trust and management. This conservative profile accepts trusted or managed synchronous non-plugin command hooks with no status message. Other plugins, ambiguous sources, asynchronous handlers and unsupported shapes leave the result unverified.

### Notifications

Keep `method` and `params`. Both turn boundaries carry `threadId` and `turn` with `id`, `status` and null `error`. Require `turn/started` with `inProgress`, then matched pairs of `hook/started` and `hook/completed`, then `turn/completed` with `completed`.

Hook parameters carry `threadId`, `turnId` and `run`. Alias `run.id` (r) and `sourcePath` as above. Preserve `startedAt` consistently, optionally shifting all timestamps by the same offset to nonnegative integers. Match both ends on ID, start time and the inventory tuple of source, source path, display order, event name and handler type. Require turn scope, synchronous execution, running then completed, null status message and empty entries. Never substitute an unrelated turn or assume success for a missing pair.

**Limits.** Run summaries lack plugin ID, command and hook key. Notifications do not certify account, stream completeness, package provenance or cold resume. The checker trusts the host for those bindings and the reduction. It cannot authenticate a capture, prove skill execution, establish replacement safeguard coverage or validate Claude. Current CI script discovery excludes this directory. Run the fixture command separately.
