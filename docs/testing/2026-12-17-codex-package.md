# Codex package discovery on 0.178.0

**Research only · KIT-680 · 17 December 2026.** Keep the shipped package in place. Integration depends on the durable safeguards in PR #11 passing, including replacement coverage for core rules, session tracking and duplicate checks. Require a separate reviewed integration and owner approval before any machine change.

## Reproduce offline

From a trusted checkout with Python 3.9+ and Git, run `bash tests/codex-package/test-package.sh`. It uses the pinned Orca Codex binary on macOS when present. Use `--require-runtime` to fail if unavailable or `--simulate` for only the portable fixture checks. A runtime failure never falls back to a simulation. Current CI script globs exclude this directory.

The [builder](../../tests/codex-package/2026-12-17-build-package.py) exports selected regular files from committed HEAD into a new directory. It rejects existing destinations. To reuse it inside another offline test, pass a new child of a private temporary directory. Nothing is registered. The generated tree contains the existing marketplace, one skills tree and its relative resources. Both variants retain helper executables used by skills.

```python
from pathlib import Path
from runpy import run_path
from tempfile import TemporaryDirectory

build = run_path("tests/codex-package/2026-12-17-build-package.py")["build_candidate"]
with TemporaryDirectory() as scratch:
    separate = build(Path(scratch) / "codex")
    shared = build(Path(scratch) / "shared", separate=False)
    # Inspect the trees here. Both disappear on exit.
```

## What Codex actually listed

The [inventory reader](../../tests/codex-package/2026-12-17-inventory.py) uses a new confined process for each sample, empty account state created by the test, a local source and synthetic cache. It calls `plugin list`, `hooks/list` and `skills/list`. Network connections and child commands are blocked. Only scratch is writable apart from null devices. A specific scratch read permission is necessary for cwd resolution and SQLite startup. No model, session, hook approval, install command or system configuration change is involved.

| Tree inspected | Zeroe handlers on 0.178.0 |
|---|---|
| Existing Claude manifest and default hook file | 4, two SessionStart, one SessionEnd and one Stop |
| Added compatibility manifest omitting `hooks`, or setting `hooks: []` | 4 each |
| Portable root manifest with Agent Plugins 1.0.0 schema, no hooks, default file present | 0 |
| Compatibility manifest with explicit empty inline map, default file present | 0 |
| Same explicit map and default file absent | 0 |
| Inline regression restoring the original declarations | 4 |

Every sample required the enabled `zeroe-agentic@zeroe` plugin, all 26 enabled skills by qualified name and path, a separate synthetic user Stop and clean inventory responses. The [test](../../tests/codex-package/2026-12-17-test-package.py) also checks relative links, resource bytes and executable bits. The Claude control stays byte-identical and its original declarations produce four events after rollback. Claude execution and actual managed-hook loading remain untested. The managed policy check compares a synthetic requirements file outside the package. No system policy was mounted.

[OpenAI packaging guidance](https://developers.openai.com/plugins/build/plugins#bundled-mcp-servers-and-lifecycle-hooks) supports explicit inline hooks and warns about default discovery. The tagged [manifest resolver](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/plugin-materialization/src/manifest.rs#L407-L436) drops empty path arrays. The [loader](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/core-plugins/src/loader.rs#L1194-L1260) falls back only for legacy layouts, including the compatibility manifest, and skips empty inline maps. Its [tests](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/core-plugins/src/loader_tests.rs#L1073-L1165) cover fallback and replacement. The portable result differs from the general documentation. Avoid relying on omission across versions.

Fresh copy, same-version recopy, old-cache upgrade, overlay, unrelated edit and rollback use **simulated file transitions**. Real Codex reads the resulting trees. A stale overlay still listed zero but failed the content and residue checks. Replacing the whole synthetic store passed. The real local updater detected a README edit. Its verification rejected the injected declaration and the real setup backup restored the old cache and configuration. Git fetch, installer locking, automatic cache selection during an actual upgrade, concurrent accounts and live rollback were outside this test.

## Smallest proposed integration after the gate

1. For this verified version, prefer a single extra `.codex-plugin/plugin.json` in the shared tree. Use the existing identity and metadata, `"skills": "./skills/"` and **`"hooks": {"hooks": {}}`**. Keep both Claude files, the marketplace root, no pinned version, the default hook file and its scripts unchanged. This keeps Git revision checks and local digest comparison viable. Test Claude discovery separately before adoption. Recheck every supported Codex version. An older reader ignoring the manifest can still find the default file.
2. If physical separation is required, generate the separate variant from the same reviewed commit. Publish nothing from this proof. A future local staging route must retain the verified source and provenance, compare generated content with installed content and preserve the previous artifact. Comparing a filtered tree with the unfiltered checkout will continually report drift. Git mode needs a verifiable source revision because this export omits Git metadata. Never edit a live cache in place.
3. In [setup](../../skills/setup-mac/2026-12-13-setup-mac.py), keep idle checks, both locks, source checks, project fallbacks and backups. Add one verification inside `codex_install_transaction` after plugin add and before returning, shared by initial setup and [updates](../../skills/setup-mac/2026-12-15-update-kit.py) through `refresh_codex_kit`. Require the reviewed manifest and source, expected tree, no stale versions or unexpected hook declarations, enabled identity, expected skills, zero kit handlers, unchanged unrelated inventory and no errors or warnings. Preserve the existing updater verification too. A same-revision legacy or stale cache needs an explicit repair preview even if the version matches. Abort on any mismatch. Use a clean supported refresh with backup, never an overlay.
4. Replace the expected four-hook success advice for this variant in setup, updater and the owner checklist. Keep the existing Stop verifier for older installs. Do not change managed policies, trust records, review prompts or hook feature flags. No kit handlers means the old successful Zeroe Stop criterion cannot apply.

## Owner validation and rollback

On **each Mac independently**, after approval, checkpoint existing work and pause starts across all accounts sharing files. Record private before/after inventories for each affected account and verify Claude’s four declarations and unrelated managed hooks by source, event, enabled state and command. Keep identifiers, hashes and logs local. Follow the existing idle procedure. Preserve Home and its bindings.

Compare fresh cwd and loaded thread inventories on the same server for a new chat and a confirmed cold resume of the existing Home. A [loaded resume can reuse state](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/app-server/src/request_processors/thread_processor.rs#L4993-L5084). Whether already-running chats refresh is unknown. Neither a restart nor a clean listing proves execution.

For each case require an authorized normal turn with `turn/completed` status `completed`. Correlate all hook starts and completions by thread, turn and run. Require no Zeroe plugin runs or review errors, successful expected host runs, working skills and evidence for the replacement safeguards. Recheck inventory after completion. A missing event stream, unmatched start, unknown source or differing account is inconclusive. Keep starts paused until both Macs pass.

On failure stop the rollout. Let the transaction restore its prior kit stores and settings. For a later reversal use an owner-approved revert PR and the reviewed previous source through the same idle, locked and backed-up procedure. Verify source and bytes, all four original kit handlers, unchanged host and Claude hooks and a successful completed legacy Stop on each Mac. Only the owner reviews any renewed trust prompt. Never copy approvals between accounts or reset chats.
