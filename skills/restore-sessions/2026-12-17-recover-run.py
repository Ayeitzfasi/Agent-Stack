"""Read one verified project's durable restart inventory. Never consume mail or resume work."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

ROUND = Path(__file__).resolve().parents[1] / "coordinate/2026-12-06-round-state.py"
SETTLED = {"completed", "succeeded", "failed", "cancelled", "canceled", "abandoned",
           "stopped", "released", "circuit_broken", "removed"}


def require(condition):
    if not condition:
        raise ValueError("inconsistent inventory")


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result)
        result[key] = value
    return result


def read(*args):
    return subprocess.run(args, capture_output=True, text=True, check=True, timeout=30).stdout


def orca(*args):
    raw = read(os.environ.get("ORCA_CLI_COMMAND") or "orca", *args, "--environment", "local", "--json")
    answer = json.loads(raw, object_pairs_hook=unique)
    require(answer["ok"] is True)
    return answer["result"]


def pages(key, *command):
    seen = set()
    extra = []
    for _ in range(100):
        result = orca(*command, *extra)
        if key == "workers":
            require(result["scope"]["run"] == command[command.index("--run") + 1])
        require(isinstance(result[key], list))
        yield from result[key]
        cursor = result.get("nextCursor")
        if not cursor:
            return
        require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.:=-]{0,1999}", cursor) and cursor not in seen)
        seen.add(cursor)
        extra = ["--cursor", cursor]
    raise ValueError("incomplete pages")


def worktrees(repo):
    # Query only this checkout's Git metadata. Never cd into a path from a worker record.
    git = ["git", "--no-lazy-fetch"]
    require(read(*git, "rev-parse", "--show-toplevel").strip() == str(Path.cwd()))
    url = read(*git, "config", "--get", "remote.origin.url").strip()
    pattern = r"(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)"
    require(re.fullmatch(pattern + re.escape(repo) + r"(?:\.git)?/?", url, re.I))
    result = {}
    for entry in read(*git, "worktree", "list", "--porcelain", "-z").split("\0\0"):
        fields = dict(line.partition(" ")[::2] for line in entry.split("\0") if line)
        branch = fields.get("branch", "")
        if branch.startswith("refs/heads/") and "prunable" not in fields:
            result[fields["worktree"]] = branch[len("refs/heads/"):]
    return result


def session_for(run, task, did, workspace_id, owner):
    snapshot = orca("orchestration", "worker-show", "--dispatch", did, "--full")
    dispatch, worker = snapshot["dispatch"], snapshot["worker"]
    require((dispatch["runId"], dispatch["taskId"], dispatch["id"]) == (run, task, did))
    require(dispatch["status"] == "dispatched" and dispatch.get("assigneeHandle") == owner)
    require(worker["dispatchId"] == did and worker["worktreeId"] == workspace_id)
    sessions = [r["sessionId"] for r in worker["residualResources"] if r.get("sessionId")]
    require(len(sessions) <= 1)
    if sessions:
        require(re.fullmatch(r"[A-Za-z0-9_-]{1,120}", sessions[0]))
        return "orca_session_id:" + sessions[0]
    if owner and owner.startswith("orca_session_id:"):
        return owner
    return None


def inventory(a):
    require(re.fullmatch(r"run_[A-Za-z0-9]{1,64}", a.run))
    require(re.fullmatch(r"[\w.-]+/[\w.-]+", a.repo))
    for value in (a.chat, a.coordinator):
        require(re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.:-]{0,199}", value))
    root = Path(os.getenv("ZEROE_AGENTIC_DIR") or Path.home() / ".zeroe-agentic") / "coordinator"
    folder = root / a.run
    path = folder / "state.json"
    require(folder.resolve() == folder and path.is_file() and not path.is_symlink())
    raw = path.read_bytes()
    state = json.loads(raw, object_pairs_hook=unique)
    require(state["version"] == 1 and state["run_id"] == a.run and state["repo"] == a.repo
            and state["project_chat"] == a.chat and state["repo_path"] == str(Path.cwd()))
    branches = worktrees(a.repo)

    def binding():
        run = orca("orchestration", "run-show", "--id", a.run, "--full")["run"]
        require(run["id"] == a.run and not run["legacy"])
        require(orca("orchestration", "run-current")["runId"] == a.run)
        current = orca("orchestration", "run-current", "--from", a.coordinator)
        require(current["runId"] == a.run)
        if run["coordinator_handle"]:
            require(run["coordinator_handle"] == a.coordinator)
        return run["consumer_generation"]

    generation = binding()
    local = json.loads(read(sys.executable, "-I", str(ROUND), "open-items", a.run, "--offline"))
    require(local["run"] == a.run and local["repo"] == a.repo and not local["errors"])
    holds = set()
    if local["differences"]:
        holds.add("dispatch-file")
    if state["settings"].get("paused") is not None:
        holds.add("paused")
    if local["freeze"]:
        holds.add("frozen")
    if local["lock"]:
        holds.add("lock")
    items = {}
    for item in pages("items", "bot", "item", "list", "--bot", "orchestrator", "--chat", a.chat, "--all"):
        require(item.get("chatId", a.chat) == a.chat)
        key = str(item["id"])
        require(re.fullmatch(r"[A-Za-z0-9_-]{1,100}", key) and key not in items)
        require(re.fullmatch(r"[a-zA-Z_-]{1,40}", item["status"]))
        items[key] = item["status"]

    listing = orca("orchestration", "task-list", "--run", a.run)
    require(listing["runId"] == a.run and not listing.get("nextCursor"))
    tasks = unique((t["id"], t) for t in listing["tasks"])
    for task, record in tasks.items():
        require(re.fullmatch(r"task_[A-Za-z0-9_-]{1,100}", task)
                and re.fullmatch(r"[a-zA-Z_-]{1,40}", record["status"]))
    opened = {k: t["status"] for k, t in tasks.items() if t["status"] not in SETTLED}
    records = unique((w["dispatchId"], w) for w in pages(
        "workers", "orchestration", "worker-list", "--run", a.run, "--full"))
    owners, spaces, sessions, workers = set(), set(), set(), {}
    for did, row in records.items():
        require(row["runId"] == a.run and re.fullmatch(r"ctx_[\w-]+", did))
        if row["dispatchStatus"] in SETTLED:
            continue
        task = row["taskId"]
        if did not in local["workers"] or task not in opened:
            holds.add("stale-dispatch")
            continue
        saved = local["workers"][did]
        view = row["projection"]
        require(saved["task_id"] == task and tasks[task]["dispatchId"] == did
                and (view["runId"], view["dispatchId"], view["taskId"]) == (a.run, did, task))
        ws = saved["worktree"]
        workspace_id = view["workspace"]["id"]
        require(workspace_id.split("::", 1)[-1] == ws and ws not in spaces)
        spaces.add(ws)
        require(branches.get(ws) == saved["branch"] and saved["branch"])
        owner = tasks[task].get("assignee")
        terminal = row.get("agentTerminalHandle")
        if terminal:
            require(owner == terminal)
        if owner:
            require(re.fullmatch(r"[A-Za-z0-9_.:-]{1,200}", owner))
            require(owner not in owners and owner != a.coordinator)
            owners.add(owner)
        else:
            holds.add("missing-assignee")
        session = session_for(a.run, task, did, workspace_id, owner)
        if session:
            require(session not in sessions and session != a.coordinator)
            sessions.add(session)
            if owner and owner.startswith("orca_session_id:"):
                require(session == owner)
        elif not terminal:
            holds.add("unidentified-chat")
        evidence = view.get("liveness") or {}
        status = evidence.get("verdict")
        if not 0 <= time.time() - (evidence.get("observedAt") or 0) / 1000 <= 90:
            holds.add("stale-observation")
        if status != "live" or row.get("terminalState") == "released":
            holds.add("check-liveness")
        if saved["status"] != "running" or row["dispatchStatus"] != "dispatched":
            holds.add("check-state")
        workers[did] = dict(task=task, assignee=owner, session=session, workspace=ws, branch=saved["branch"],
                            liveness=status or "unknown", status=saved["status"])
    if set(local["workers"]) != set(workers) or any(
            tasks[k].get("dispatchId") and tasks[k]["dispatchId"] not in workers for k in opened):
        holds.add("unmatched-work")
    require(binding() == generation and path.read_bytes() == raw and worktrees(a.repo) == branches)
    return dict(run=a.run, chat=a.chat, coordinator=a.coordinator, generation=generation,
                items=items, tasks=opened, workers=workers, queue=local["queue"],
                pull_requests=list(local["prs"]), holds=sorted(holds), mode="inventory-only")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("run", "repo", "chat", "coordinator"):
        parser.add_argument("--" + name, required=True)
    try:
        print(json.dumps(inventory(parser.parse_args()), sort_keys=True))
    except (ValueError, TypeError, KeyError, AttributeError, OSError, subprocess.SubprocessError):
        sys.exit("Hold recovery. Verify project, run binding, inventory and workspace identities.")
