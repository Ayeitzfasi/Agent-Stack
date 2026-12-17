# Codex package discovery on 0.178.0

**Offline proof · KIT-680 and KIT-681 · 17 December 2026.** The [Codex manifest](../../.codex-plugin/plugin.json) uses the shared skills and an explicit empty inline map. Owner approval and separate validation are required before any machine change. Run `bash skills/setup-mac/test-codex-hook-safeguards.sh` first. Written rules, verified run recovery and local and CI duplicate checks remain essential. Codex loses automatic rule injection, register-based interruption detection and usage attribution, and the Stop warning.

## Reproduce offline

From a trusted checkout with Python 3.9+ and Git, run `bash tests/codex-package/test-package.sh`. It uses the pinned Orca Codex binary on macOS when present. Use `--require-runtime` to fail if unavailable or `--simulate` for only the portable fixture checks. A runtime failure never falls back to a simulation. Current CI script globs exclude this directory.

The [builder](../../tests/codex-package/2026-12-17-build-package.py) exports the full committed HEAD tree of regular files into a new directory. It rejects existing destinations. To reuse it inside another offline test, pass a new child of a private temporary directory. Nothing is registered. The generated tree contains the existing marketplace, one skills tree and its relative resources. The shared variant uses the committed manifest unchanged. Only scratch controls remove the manifest or the default hook file. Both variants retain helper executables used by skills.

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
| Legacy control with Claude manifest and default hook file | 4, two SessionStart, one SessionEnd and one Stop |
| Added compatibility manifest omitting `hooks`, or setting `hooks: []` | 4 each |
| Portable root manifest with Agent Plugins 1.0.0 schema, no hooks, default file present | 0 |
| Compatibility manifest with explicit empty inline map, default file present | 0 |
| Same explicit map and default file absent | 0 |
| Inline regression restoring the original declarations | 4 |

Every sample required the enabled `zeroe-agentic@zeroe` plugin, all 26 enabled skills by qualified name and path, a separate synthetic user Stop and clean inventory responses. The [test](../../tests/codex-package/2026-12-17-test-package.py) also checks relative links, resource bytes and executable bits. The Claude control stays byte-identical and its original declarations produce four events after rollback. Claude execution and actual managed-hook loading remain untested. The managed policy check compares a synthetic requirements file outside the package. No system policy was mounted.

[OpenAI packaging guidance](https://developers.openai.com/plugins/build/plugins#bundled-mcp-servers-and-lifecycle-hooks) supports explicit inline hooks and warns about default discovery. The tagged [manifest resolver](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/plugin-materialization/src/manifest.rs#L407-L436) drops empty path arrays. The [loader](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/core-plugins/src/loader.rs#L1194-L1260) falls back only for legacy layouts, including the compatibility manifest, and skips empty inline maps. Its [tests](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/core-plugins/src/loader_tests.rs#L1073-L1165) cover fallback and replacement. The portable result differs from the general documentation. Avoid relying on omission across versions.

Fresh copy, same-version recopy, old-cache upgrade, overlay, unrelated edit and rollback use **simulated file transitions**. Real Codex reads the resulting trees. A stale overlay still listed zero but failed the content and residue checks. Replacing the whole synthetic store passed. The real local updater detected a README edit. Its verification rejected the injected declaration and the real setup backup restored the old cache and configuration. Git fetch, installer locking, automatic cache selection during an actual upgrade, concurrent accounts and live rollback were outside this test.

## Setup and refresh

The runtime test also passes real confined marketplace, plugin, hook and skill discovery to the [setup transaction](../../skills/setup-mac/2026-12-13-setup-mac.py) on a synthetic local upgrade. It substitutes a fresh file copy for plugin add and simulates an idle machine. Real installation and fetching remain untested.

Use a separate reviewed checkout for `setup-mac` and [updates](../../skills/setup-mac/2026-12-15-update-kit.py). An enabled installation can need a repair even at the same revision. Verify the configured source first. The transaction preserves the project fallbacks, checks for open sessions under the account and shared plugin locks and backs up the stores and configuration. It stages the old Zeroe cache aside before adding the plugin. It requires the reviewed manifests and Claude declarations, matching files and executable bits, one local version, the configured Git head for Git sources, enabled skills at the expected paths, no Zeroe hooks and unchanged unrelated hooks. The updater also checks the approved preview. Failure restores the prior stores and configuration.

Recheck on each runtime version. Omitting the map or using an empty array can rediscover the default file. Older readers can ignore the manifest. Never infer the variant from a version string. The old `--check-stop` evidence verifier applies only to legacy installations.

### Git marketplace receipts

Codex 0.178.0 [writes a receipt on Git upgrade](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/core-plugins/src/marketplace_upgrade.rs#L324-L343). Its [activation code](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/core-plugins/src/marketplace_upgrade/activation.rs#L245-L259) records the configured source, ref, sparse paths and checked-out revision. The kit lists `./` as the plugin source, so [recursive copying](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/plugin-materialization/src/store.rs#L777-L803) can carry the root file into the installed copy. [Initial add](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/core-plugins/src/marketplace_add.rs#L169-L192) can leave it absent.

Preview checks the installed copy. Installation checks the catalog and installed copy separately. In either Git tree, only an untracked, regular, single-link root `.codex-marketplace-install.json` can be excluded from comparison. It must be non-executable, at most 4096 bytes, with exactly the five expected fields, the configured Git URL and ref (null for an omitted ref), no sparse paths and the full local HEAD. Git still supplies every tracked blob and executable flag. Local folder comparisons include the file. A repair warning warrants investigation. Leave the receipt in place.

Run `bash skills/setup-mac/2026-12-13-test-setup-mac.sh` and `bash skills/setup-mac/2026-12-15-test-update-kit.sh` for real temporary Git histories with simulated Codex commands. These exercise fresh installation, differing receipt presence, same-revision preview, upgrade and rollback. The confined runtime test above covers local discovery only.

## Owner validation and rollback

On **each Mac independently**, after approval, checkpoint existing work and pause starts across all accounts sharing files. Record private before/after inventories for each affected account and verify Claude’s four declarations and unrelated managed hooks by source, event, enabled state and command. Keep identifiers, hashes and logs local. Follow the existing idle procedure. Preserve Home and its bindings.

Compare fresh cwd and loaded thread inventories on the same server for a new chat and a confirmed cold resume of the existing Home. A [loaded resume can reuse state](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/app-server/src/request_processors/thread_processor.rs#L4993-L5084). Whether already-running chats refresh is unknown. Neither a restart nor a clean listing proves execution.

For each case require an authorized normal turn with `turn/completed` status `completed`. Correlate all hook starts and completions by thread, turn and run. Require no Zeroe plugin runs or review errors, successful expected host runs, working skills and evidence for the replacement safeguards. Recheck inventory after completion. A missing event stream, unmatched start, unknown source or differing account is inconclusive. Keep starts paused until both Macs pass.

On failure stop the rollout. Let the transaction restore its prior kit stores and settings. For a later reversal use an owner-approved revert PR and the reviewed previous source through the same idle, locked and backed-up procedure. Verify source and bytes, all four original kit handlers, unchanged host and Claude hooks and a successful completed legacy Stop on each Mac. Only the owner reviews any renewed trust prompt. Never copy approvals between accounts or reset chats.
