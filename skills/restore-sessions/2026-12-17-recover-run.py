"""Read one verified project's durable restart inventory. Never consume mail or resume work."""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

ROUND = Path(__file__).resolve().parents[1] / "coordinate/2026-12-06-round-state.py"
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("round_state", ROUND)
rs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rs)
home = rs.home()
SETTLED = rs.SETTLED_DISPATCH | {"removed"}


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
    result = answer["result"]
    require(not result.get("partialHostErrors") and not result.get("warnings"))
    return result


def pages(key, *command, bot=None):
    seen, extra, count, total = set(), [], 0, None
    for _ in range(100):
        result = orca(*command, *extra)
        if key == "workers":
            require(result["scope"]["run"] == command[command.index("--run") + 1])
        if bot and key == "items":
            require((result["botId"], result["botName"]) == bot)
        if key == "workers" and bot:
            require(result["scope"]["source"] == "flag" and "total" in result["page"])
        rows = result[key]
        require(isinstance(rows, list))
        count += len(rows)
        yield from rows
        page = result.get("page", result)
        cursor = page.get("nextCursor")
        for meta in (result, page):
            require(meta.get("nextCursor", cursor) == cursor)
            require(meta.get("hasMore", bool(cursor)) is bool(cursor))
            if "total" in meta:
                require(type(meta["total"]) is int and total in (None, meta["total"]))
                total = meta["total"]
                require(count <= total)
        require(cursor is None or isinstance(cursor, str) and cursor)
        if not cursor:
            require(total is None or count == total)
            return
        require(rows and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.:=-]{0,1999}", cursor) and cursor not in seen)
        seen.add(cursor)
        extra = ["--cursor", cursor]
    raise ValueError("incomplete pages")


def project_items(a):
    """Use the bound Home only. Titles are never worker identities."""
    bot = (a.bot_id, a.bot) if a.bot else None
    selector = ["--here"] if bot else ["--bot", "orchestrator", "--chat", a.chat]
    items, links, uids = {}, {}, set()
    for row in pages("items", "bot", "item", "list", *selector, "--all", bot=bot):
        status = row["status"]
        require(re.fullmatch(r"[a-zA-Z_-]{1,40}", status))
        if not bot and "number" not in row:
            require(row["chatId"] == a.chat)
            key = str(row["id"])
            require(re.fullmatch(r"[A-Za-z0-9_-]{1,100}", key) and key not in items)
            items[key] = status
            continue
        require(row["chat"]["id"] == a.chat and (not bot or row["chat"]["kind"] == "home"))
        if bot:
            require(row["owner"]["botId"] == a.bot_id)
            require(status in {"in_progress", "planned", "waiting", "needs_you", "closed"})
        uid, number = row["uid"], row["number"]
        require(type(number) is int and number > 0 and str(number) not in items)
        require(re.fullmatch(r"[A-Za-z0-9_.:-]{1,160}", uid) and uid not in uids)
        uids.add(uid)
        items[str(number)] = dict(uid=uid, status=status, classification="unlinked")
        require(isinstance(row["links"], list))
        for link in row["links"]:
            if link["kind"] == "dispatch":
                did = link["ref"].removeprefix("dispatch:")
                require(rs.DISPATCH_RE.fullmatch(did) and did not in links)
                links[did] = number
    return items, links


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


def session_for(run, task, did, workspace_id, owner, failed=False):
    snapshot = orca("orchestration", "worker-show", "--dispatch", did, "--full")
    dispatch, worker = snapshot["dispatch"], snapshot["worker"]
    require((dispatch["runId"], dispatch["taskId"], dispatch["id"]) == (run, task, did))
    require(worker["dispatchId"] == did and worker["worktreeId"] == workspace_id)
    if failed:
        require(dispatch["status"] == "failed")
        return None
    require(dispatch["status"] == "dispatched" and dispatch.get("assigneeHandle") == owner)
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
            and state["repo_path"] == str(Path.cwd()))
    require("pending_bind" not in state and "pending_home" not in state)
    require(bool(a.bot) == bool(a.bot_id) == ("home" in state))
    require(state["project_chat"] == a.chat)
    if a.bot:
        require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,63}", a.bot))
        require(re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.:-]{0,199}", a.bot_id))
        route = state["home"]
        require(a.coordinator == "orca_session_id:" + a.chat)
        require((route["chat"], route["bot"], route["bot_id"]) == (a.chat, a.bot, a.bot_id))
        require(type(route["repo_id"]) is int and route["repo_id"] > 0
                and type(route["generation"]) is int)
    branches = worktrees(a.repo)

    def binding():
        if a.bot:
            # Use exactly the same caller, immutable project, competing-run and
            # generation checks as a Home heartbeat, without taking a lock.
            home.verify(rs, state)
            return route["generation"]
        run = orca("orchestration", "run-show", "--id", a.run, "--full")["run"]
        require(run["id"] == a.run and not run["legacy"])
        require(orca("orchestration", "run-current")["runId"] == a.run)
        require(run["coordinator_handle"] == a.coordinator)
        require(type(run["consumer_generation"]) is int)
        return run["consumer_generation"]

    generation = binding()
    local = json.loads(read(sys.executable, "-I", str(ROUND), "open-items", a.run, "--offline"))
    require(local["run"] == a.run and local["repo"] == a.repo and not local["errors"])
    holds = set()
    if "pending_start" in state:
        holds.add("pending-start")
    if local["differences"]:
        holds.add("dispatch-file")
    if state["settings"].get("paused") is not None:
        holds.add("paused")
    if local["freeze"]:
        holds.add("frozen")
    if local["lock"]:
        holds.add("lock")
    items, links = project_items(a)
    listing = orca("orchestration", "task-list", "--run", a.run)
    require(listing["runId"] == a.run and listing.get("total", len(listing["tasks"])) == len(listing["tasks"]))
    tasks = unique((t["id"], t) for t in home.inventory(listing, "tasks"))
    for task, record in tasks.items():
        require(record.get("runId", a.run) == a.run and re.fullmatch(r"task_[A-Za-z0-9_-]{1,100}", task)
                and re.fullmatch(r"[a-zA-Z_-]{1,40}", record["status"]))
    opened = {k: t["status"] for k, t in tasks.items() if t["status"] not in SETTLED}
    groups = classify_workers(a, state, local, tasks, opened, branches, items, links, holds)
    require(binding() == generation and path.read_bytes() == raw and worktrees(a.repo) == branches)
    return dict(run=a.run, repo=a.repo, repo_id=state.get("home", {}).get("repo_id"),
                chat=a.chat, coordinator=a.coordinator, generation=generation,
                bot=a.bot, bot_id=a.bot_id, items=items, tasks=opened, queue=local["queue"],
                pull_requests=list(local["prs"]), holds=sorted(holds), mode="inventory-only", **groups)


def classify_workers(a, state, local, tasks, opened, branches, items, links, holds):
    records = unique((w["dispatchId"], w) for w in pages(
        "workers", "orchestration", "worker-list", "--run", a.run, "--full", bot=a.bot))
    workers, paused, deferred, uncertain = {}, {}, {}, {}
    owners, spaces, sessions = set(), set(), set()
    for did in links.keys() - records.keys():
        items[str(links[did])]["classification"] = "unknown"
        holds.add("unknown-dispatch")
    for did, row in records.items():
        require(row["runId"] == a.run and rs.DISPATCH_RE.fullmatch(did))
        task = row["taskId"]
        if row.get("resource"):
            require(row["resource"]["ownerDispatchId"] == did or row["dispatchStatus"] in SETTLED)
        number = links.get(did)
        item = items.get(str(number))
        planned = item and item["status"] == "planned"
        settled = row["dispatchStatus"] in SETTLED
        # Offline open-items intentionally omits failed attempts. Never revive one
        # on the strength of a retained workspace or a similar item title.
        failed = (planned and row["dispatchStatus"] == "failed" and row["workerState"] == "failed"
                  and tasks.get(task, {}).get("status") == "failed")
        if a.bot and row["dispatchStatus"] == "failed" and not failed and row["workerState"] != "stopped":
            holds.add("check-attempt")
            if item:
                item["classification"] = "unknown"
            continue
        if settled and not failed:
            if item and item["classification"] == "unlinked":
                item["classification"] = "settled"
            continue
        saved = state["workers"].get(did) if failed else local["workers"].get(did)
        if not saved or task not in tasks or (not failed and task not in opened):
            holds.add("stale-dispatch")
            if item:
                item["classification"] = "unknown"
            continue
        view = row["projection"]
        require(saved["task_id"] == task and
                (view["runId"], view["dispatchId"], view["taskId"]) == (a.run, did, task))
        ws = saved["worktree"]
        workspace_id = view["workspace"]["id"]
        require(workspace_id.partition("::")[2] == ws and ws not in spaces)
        spaces.add(ws)
        require(branches.get(ws) == saved["branch"] and saved["branch"])
        if a.bot:
            home.workspace(rs, state, ws, saved["branch"])
            if item:
                require(type(state["workers"][did]["item"]) is int and state["workers"][did]["item"] == number)
        if a.bot and not item:
            holds.add("unlinked-worker")
            continue
        if item:
            require(item["classification"] in {"unlinked", "settled"})
        if failed:
            session_for(a.run, task, did, workspace_id, None, failed=True)
            require(row["terminalState"] == "released")
            require(saved["status"] == "failed" and tasks[task].get("dispatchId") in (None, did))
            deferred[did] = dict(task=task, item=number, workspace=ws, branch=saved["branch"], status="failed")
            item["classification"] = "deferred"
            holds.add("deferred-attempt")
            continue
        require(tasks[task]["dispatchId"] == did)
        require(row["dispatchStatus"] == "dispatched")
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
        fresh = 0 <= time.time() - (evidence.get("observedAt") or 0) / 1000 <= 90
        live = status == "live" and row.get("terminalState") != "released"
        if a.bot:
            live = live and row["terminalState"] == "active" and row["workerState"] == "ready"
        if not fresh:
            holds.add("stale-observation")
        if not live:
            holds.add("check-liveness")
        activity = (view.get("stage") or {}).get("activity", "unknown")
        if saved["status"] not in ("running", "idle") or tasks[task]["status"] != "dispatched":
            holds.add("check-state")
        info = dict(task=task, assignee=owner, session=session, workspace=ws, branch=saved["branch"],
                    liveness=status or "unknown", status=saved["status"])
        if item:
            info.update(item=number, activity=activity)
        if planned or saved["status"] == "idle":
            paused[did] = info
            holds.add("planned-work")
            if item:
                item["classification"] = "paused"
            if activity not in ("idle", "done"):
                holds.add("check-activity")
        else:
            active = not item or (item["status"] in ("in-progress", "in_progress") and activity == "working")
            if not active:
                holds.add("check-activity")
            known = (fresh and live and active and owner and (terminal or session)
                     and saved["status"] == "running" and tasks[task]["status"] == "dispatched")
            if item:
                item["classification"] = "worker" if known else "unknown"
            target = workers if known else uncertain
            target[did] = info
    for did, saved in state["workers"].items():
        if saved["status"] == "failed" and did not in records:
            holds.add("missing-attempt")
    matched = workers.keys() | paused.keys() | uncertain.keys()
    if set(local["workers"]) != matched or any(
            tasks[k].get("dispatchId") and tasks[k]["dispatchId"] not in matched for k in opened):
        holds.add("unmatched-work")
    return dict(workers=workers, paused_workers=paused, deferred=deferred, uncertain=uncertain)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bot")
    parser.add_argument("--bot-id")
    for name in ("run", "repo", "chat", "coordinator"):
        parser.add_argument("--" + name, required=True)
    try:
        print(json.dumps(inventory(parser.parse_args()), sort_keys=True))
    except (ValueError, TypeError, KeyError, AttributeError, OSError, subprocess.SubprocessError, SystemExit) as exc:
        if isinstance(exc, SystemExit) and exc.code != 3:
            raise
        sys.exit("Hold recovery. Verify project, run binding, inventory and workspace identities.")
