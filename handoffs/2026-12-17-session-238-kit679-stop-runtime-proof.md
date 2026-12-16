# KIT-679 · Handoff for the isolated Codex inventory probe

## Goal
Separate plugin trust rejection from command behavior under the [session brief](../docs/briefs/BRIEF-session-238-stop-runtime-proof.md). Related report [#66711](https://github.com/openai/codex/issues/66711).

## State
At this checkpoint `session-238-kit679-stop-runtime-proof` had reached `d8d35c1`, before PR creation. All 13 offline checks passed. No app build applies.

## Done
The [source trace and fixture results](../docs/testing/2026-12-17-stop-runtime.md) distinguish cached declarations, fresh fingerprints and a real kit handler invocation.

## Not done
Attribute the failed Home run, then compare the effective handler inputs and prove a completed Stop for that source.

## Next step
Ask the host maintainer for a sanitized correlation of the next authorized Stop completion with its source on the owning server.

## Decisions
Stop the optional listing probe. Its result could not substitute for an execution event. Keep the fixture isolated.

## Tried and failed
Two macOS sandbox profiles around a disposable Codex 0.178.0 app-server with an empty environment rebuilt for the fixture returned no configuration reply. Both restricted reads, writes, execution and network access. Even the confined version check exited 134 without diagnostics. Cause unknown. Scratch files removed.

## Blocked on
No owner action requested. Host event evidence requires a separately authorized observation.

## Unverified
Neither the identity of the failing plugin nor a stale snapshot after restart is established.

## Where things are
Run `bash skills/coordinate/2026-12-17-test-stop-trust.sh`. No credentials required.

## Where this reader works
Do not retry by weakening confinement, touching live settings, starting user threads or granting approvals. The portable test does not require the macOS runtime.
