# When trusted hooks fail at Stop

On Orca 1.4.310 with Codex 0.178.0, fresh discovery showed four trusted Zeroe commands. An affected Home still reported “plugin contents changed; hook approval required” after a completed turn. We have no matched capture of that Home’s execution state. The installer issue below can expose running sessions to changes. It does **not** establish what happened in that Home.

## What Codex checks

- [Discovery](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/hooks/src/engine/discovery.rs#L879-L971) builds runtime handlers with the plugin root, declaration and stored approval. Listing also [scans the bundle](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/hooks/src/engine/discovery.rs#L307-L315). A fresh listing can see a different root or approval from a retained handler.
- [Execution](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/hooks/src/engine/plugin_trust.rs#L27-L70) scans again before running the command. The quoted error means the comparison returned false. The declaration, approved contents or legacy baseline can disagree. A scan or migration I/O error follows a separate path. Listing can itself create a legacy baseline. Never use it as a guaranteed read-only probe or edit the baseline.
- The [bundle fingerprint](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/hooks/src/engine/plugin_fingerprint.rs) covers relative names, directories and file contents, including Git metadata if present. It skips `__pycache__`, `.pyc`, `.venv` and `.egg-info` entries. Identical trees at different roots can have the same fingerprint. Check the root separately.

## Reproduce in isolation

Run `bash skills/setup-mac/2026-12-13-test-setup-mac.sh` and `bash skills/setup-mac/2026-12-15-test-update-kit.sh`. These use disposable homes and simulated clients. No live installation, approval, model or session is needed.

1. Give the direct installer an existing shared cache and a simulated open Codex process. Before the guard, the installer reached marketplace refresh and plugin add despite its printed warning. It also proceeded inside Codex and when the process list was unavailable. It now refuses all three and checks again under the install locks. These checks cannot prevent a later launch.
2. The updater skips a current copy. Its Git preview reads HEAD with optional locks off. The local comparison ignores housekeeping such as Git metadata. Neither comparison establishes trust. In the disposable copy, changing `.git/FETCH_HEAD`, `.DS_Store` or a guide-like file changed the fixture fingerprint at identical HEAD. Bytecode did not. In a separate disposable repository, touching a tracked file’s timestamp then running ordinary Git status changed the index while file bytes and HEAD stayed equal. Never try that on the installation.
3. To isolate the upstream comparison, retain the runtime approval for tree A. Change only a metadata file in the fixture to produce tree B before Stop. The old content approval cannot match B. A separate listing against an unchanged copy of A can still be trusted. With matching approval and unchanged A in both places, expect success. If that control fails, compare the running handler’s root and approval with discovery in the same process. The kit tests model these inputs and consume synthetic events. They do not run the Codex engine.

The kit’s [Stop command](../../hooks/2026-12-12-dupcheck-stop.sh) checks the project directory and runs the project’s duplicate check only for eligible workers. It can exit successfully without output. A pre-command trust rejection cannot come from this script. The setup process check requests executable names only. The installer’s marketplace, cache and configuration writes remain inside its existing transaction.

## Check existing evidence privately

Use `python3 -I skills/setup-mac/2026-12-15-update-kit.py --check-stop` from a reviewed checkout. Pipe one JSON object of at most 64 KiB on standard input from an authorised local diagnostic source. This option never contacts Codex, looks up paths, reads account files or changes approvals. It cannot establish the provenance of supplied records. Use only one verified account, Home and folder with exactly one Zeroe Stop attempt. If the client lacks these records, leave the result unverified. Do not collect histories or paste logs into chat.

| Field | Keep only these fields from the same observation |
|---|---|
| `before`, `after` | One [hooks/list data row](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/app-server-protocol/schema/json/v2/HooksListResponse.json) on each side of the turn. Keep `cwd`, `errors`, `warnings` and all Zeroe `hooks` with `pluginId`, `source`, `sourcePath`, `eventName`, `displayOrder`, `enabled`, `handlerType`, `trustStatus`, `currentHash`. |
| `hook` | The `hook/completed` method and [params](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/app-server-protocol/schema/json/v2/HookCompletedNotification.json) with `threadId`, `turnId` and `run` fields `eventName`, `source`, `sourcePath`, `displayOrder`, `handlerType`, `scope`, `status`, `entries`. |
| `turn` | The `turn/completed` method and [params](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/app-server-protocol/schema/json/v2/TurnCompletedNotification.json) with `threadId`, `turn.id` and `turn.status` only. Omit items and all message content. |

Keep array lengths but remove any warning, error or entry text. A clean match requires four enabled trusted commands, stable listings and a completed Zeroe Stop without entries on the completed turn. Exit 0 applies only to that turn. An approval gap, execution problem or incomplete comparison returns 1. Follow the [recovery steps](../2026-12-13-kit-upgrade-procedure.md#verify-stop-after-a-change-or-warning) and share only the category.
