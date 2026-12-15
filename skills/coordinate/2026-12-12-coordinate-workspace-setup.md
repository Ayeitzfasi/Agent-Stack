# Coordinate: running a repo's setup script when Orca makes a workspace

A reference file of the coordinate skill (`SKILL.md` beside it), read only for the rare cases of step g's setup choice. It is not a skill. `<plugin root>` is as `SKILL.md`'s "The tools" says. Plan task: "Template: workspace setup, secrets and seed data" (KIT-167).

## What Orca does

Orca reads a repo's `orca.yaml` (Orca 1.4.305's own reader, read on this Mac on 12 Dec 2026): `scripts.setup` runs in every new workspace, `scripts.archive` runs before a workspace is removed, and `setupAgentStartupPolicy` is `start-immediately` (Orca's default) or `wait-for-setup`. Setup runs in the workspace's first terminal, as a shell script, outside Claude Code.

- `orca worktree create --setup run` runs the setup script even when nobody approved it in Orca; `--setup skip` never runs it; `--setup inherit` follows the repo's setting in Orca, which skips a setup script nobody approved or one whose text changed since.
- The archive script runs only when a remove is given `--run-hooks`. The round's clean-up does not pass it. A failed archive script blocks the remove.
- **`worktree create` does not wait for setup.** In Orca 1.4.305's code, create starts the setup script in the workspace's first terminal and returns at once, its answer giving the setup state as `running`. `setupAgentStartupPolicy: wait-for-setup`, which the template's `orca.yaml` sets, holds back only an agent started with the workspace (`--agent`); the round starts its worker later, in its own terminal, so that setting does not cover it.
- So the round does not wait itself, and no Orca setting is needed: the worker's spec begins with `bash scripts/setup.sh`, and the template's `setup.sh` takes a lock in the workspace (`.local/setup.lock`). A worker that starts while Orca's run is still installing waits for it, then finds everything done. It also covers a workspace whose setup was skipped.

## The choice: `2026-12-12-setup-choice.py`

`decide` prints `{"setup": "run"|"skip", "reason": ...}`. It says `run` only when both hold:

1. main's `orca.yaml` is byte for byte the starter template's, or its fingerprint is in the approved file because it passed the adopt check below;
2. the branch's `orca.yaml` and every repo file it names, directly or through the files they name (`scripts/setup.sh`, then `scripts/check.sh`, `package.json` and so on), are the same as main's, on both the local branch and `origin/<branch>`. A new branch starts from main, so it counts as unchanged.

Anything else is `skip`: no `orca.yaml`, one nobody checked, a branch that changed it or a named file, or anything it could not read. A kit repo with no `orca.yaml` is always `skip`.

## The adopt check (`/adopt-repo`)

A repo brought in with its own `orca.yaml` has its setup and archive scripts read by the coordinator before any round passes `--setup run`. It passes only when:

- the setup script only installs from the lockfile and writes inside the workspace;
- neither script deletes anything outside the workspace, pushes, merges, deploys or touches a real database;
- the archive script does nothing that can lose work.

On a pass, run `python3 -I <plugin root>/skills/coordinate/2026-12-12-setup-choice.py fingerprint --repo <repo_path>` and add its value to `~/.zeroe-agentic/setup-approved.json` (`$ZEROE_AGENTIC_DIR/setup-approved.json` when that is set) with the Write tool, as `"<fingerprint>": "<owner/repo>, <date>, adopt check passed"`. The fingerprint covers `orca.yaml` and every file it names, so any later change to them on main turns the choice back to `skip` until the check is done again. On a fail, record nothing: the repo's workspaces are made with `--setup skip`, and the failure goes in the adopt pull request.

## When setup is skipped or fails

- `skip` costs nothing: the worker runs `bash scripts/setup.sh` as its first step.
- A setup that fails in the workspace's terminal does not stop the worker. Its first step runs setup again and stops on the same error, such as a missing secret, which it raises with `ask`. A missing development secret is the owner's to add (`docs/2026-12-12-secrets.md` in the project).
