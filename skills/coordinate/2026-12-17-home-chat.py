"""Home-only operations of round-state. Orca supplies the caller, never a forwarded handle."""
import argparse
import fcntl
import json
import os
import re
import sys
from pathlib import Path


def require(ok, message):
    if not ok:
        print("Home held: " + message, file=sys.stderr)
        raise SystemExit(3)


def orca(rs, *args):
    rc, out, _ = rs.tool([os.getenv("ORCA_CLI_COMMAND") or "orca", *args, "--json"])
    reply = json.loads(out or "{}")
    if rc or reply.get("ok") is not True:
        if args[1] in ("worker-start", "run-use"):
            print("Keep the original request and follow Orca recovery. Do not retry.", file=sys.stderr)
        code = (reply.get("error") or {}).get("code", "")
        reason = code if re.fullmatch(r"[a-z_]{1,80}", code) else "unconfirmed"
        require(False, f"{args[1]} {reason}. Inspect the receipt before any recovery.")
    return reply["result"]


def identity(rs, st, route):
    path, repo = st["repo_path"], st["repo"]
    require(Path(path).resolve() == Path(path) and (Path(path) / ".git").is_dir()
            and not (Path(path) / ".git").is_symlink()
            and rs.matches_origin(path, repo), "checkout or origin changed")
    _, info, _ = rs.gh_json(["api", "--hostname", "github.com", "repos/" + repo],
                             cwd=rs.run_dir(st["run_id"]))
    require(info and info["id"] == route["repo_id"] and info["full_name"].lower() == repo.lower(),
            "GitHub project changed")
    chats = orca(rs, "bot", "chats")
    homes = [c for c in chats["chats"] if c["home"] is True and c["closed"] is False]
    require(chats["bot"] == route["bot"] and len(homes) == 1 and homes[0]["self"] is True
            and homes[0]["id"] == route["chat"], "use this project's own open Home chat")
    for path in rs.COORD.glob("*/state.json"):
        if path == rs.state_path(st["run_id"]):
            continue
        other = json.loads(path.read_text())
        saved = other.get("home") or other.get("pending_bind") or {}
        require(other["repo"].lower() != repo.lower() and other["repo_path"] != st["repo_path"]
                and other.get("project_chat") != route["chat"] and saved.get("bot") != route["bot"]
                and saved.get("repo_id") != route["repo_id"], "another run records this project or Home")


def binding(rs, run):
    current = orca(rs, "orchestration", "run-current")["runId"]
    shown = orca(rs, "orchestration", "run-show", "--id", run, "--full")["run"]
    # Chats can have a null coordinator_handle even while bound. Never infer vacancy.
    generation = shown["consumer_generation"]
    require(shown["id"] == run and shown["coordinator_handle"] is None and not shown["legacy"]
            and type(generation) is int and generation >= 0, "ambiguous run or incumbent")
    return current, generation


def check_lock(rs, st, token):
    lock = st.get("lock") or {}
    require(lock.get("home") and token and token == lock.get("token")
            and not rs.lock_is_stale(lock, st["settings"]), "lost or stale lock")


def verify(rs, st):
    route = st.get("home")
    require(route and st["project_chat"] == route["chat"], "missing or changed route")
    if st.get("lock"):
        check_lock(rs, st, st["lock"]["token"])
    identity(rs, st, route)
    require(binding(rs, st["run_id"]) == (st["run_id"], route["generation"]), "binding changed")


def bind(rs, st, a):
    require(not st.get("home") and st.get("project_chat") == a.previous_chat
            and st["repo"].lower() == a.repo.lower() and st["repo_path"] == a.repo_path
            and a.repo_id > 0 and a.bot and a.chat, "check the agreed project and previous route")
    route = dict(bot=a.bot, chat=a.chat, repo_id=a.repo_id)
    identity(rs, st, route)
    current, generation = binding(rs, a.run)
    require(current in (None, a.run) and generation == a.handover_generation,
            "different current run or changed handover generation")
    if current is None:
        require("pending_bind" not in st, "resolve the earlier bind first")
        st["pending_bind"] = dict(route, generation=generation)
        rs.save(a.run, st)
        orca(rs, "orchestration", "run-use", "--id", a.run)
        current, generation = binding(rs, a.run)
        require(current == a.run and generation > a.handover_generation, "bind not confirmed")
    if "pending_bind" in st:
        require(generation > st["pending_bind"]["generation"]
                and all(st["pending_bind"][k] == v for k, v in route.items()), "different pending Home")
        del st["pending_bind"]
    st.update(home=dict(route, generation=generation), project_chat=a.chat)
    verify(rs, st)
    rs.save(a.run, st)
    print("Home bound and verified.")


def workspace(rs, st, path, branch):
    usage = rs.load_usage()
    root, _ = usage.workspaces_root(st)
    ws = Path(path)
    require(root and root not in usage.home_and_above() and Path(root) in ws.parents and ws.resolve() == ws and (ws / ".git").is_file()
            and branch.lower() not in rs.PROTECTED and not branch.lower().startswith(("prod", "refs/")),
            "unsafe worker workspace or branch")
    rc, out, _ = rs.tool(rs.safe_git(st["repo_path"]) + ["worktree", "list", "--porcelain", "-z"])
    require(not rc and any("worktree " + path in row.split("\0") and "branch refs/heads/" + branch
                          in row.split("\0") for row in out.split("\0\0")), "wrong checkout or branch")


def linked_item(rs, st, number):
    result = orca(rs, "bot", "item", "list", "--here")
    matches = [i for i in result["items"] if i["number"] == number]
    require(number > 0 and len(matches) == 1 and matches[0]["owner"]["botId"] == result["botId"]
            and matches[0]["chat"]["id"] == st["home"]["chat"]
            and matches[0]["status"] in ("planned", "in-progress", "waiting"), "check the linked Home item")


def start(rs, st, a):
    require(not st.get("pending_start"), "reconcile the previous launch first")
    linked_item(rs, st, a.item)
    workspace(rs, st, a.worktree, a.branch)
    active = orca(rs, "orchestration", "worker-list", "--run", a.run, "--terminal-state", "active")
    require(isinstance(active["workers"], list) and not active.get("nextCursor")
            and all(w["dispatchId"] in st["workers"] for w in active["workers"]),
            "incomplete worker count or unrecorded start")
    a.live = len(active["workers"])
    rows = [t for t in rs.ready(a)["start"] if t["queue_file"] == a.queue_file]
    require(len(rows) == 1, "task is held or already started")
    task = rows[0]
    q = Path(a.queue_file)
    require(not q.is_symlink() and not (q.parent / "started" / q.name).exists(),
            "queue file is linked or already started")
    title = task["title"]
    if st["settings"]["branch_style"] == "ledger":
        ledger = rs.load_module("ledger", rs.PLUGIN_ROOT / "skills/zeroe-ledger/2026-12-06-zeroe-ledger.py")
        match = ledger.BRANCH_RE.fullmatch(a.branch)
        require(match, "need the reserved Ledger branch")
        number, item, slug = match.groups()
        try:
            key = ledger.repo_key(st["repo_path"], "origin", None)
            with ledger.Reservations(key) as reservations:
                require(any(r["branch"] == a.branch and r["state"] == "reserved"
                            for r in reservations.data["reservations"]), "branch not reserved")
        except ledger.Refuse:
            require(False, "cannot verify Ledger reservation")
        queued, _, name = task["branch"].partition("/")
        require(task["branch"] == a.branch or (queued.lower().replace("-", "") == item and name == slug),
                "wrong reservation")
        title = f"Session {number}: {title}"
    else:
        require(task["branch"] == a.branch, "wrong queued branch")
    require(not any(w["branch"] == a.branch or w["worktree"] == a.worktree
                    for w in st["workers"].values()), "workspace or branch already assigned")
    rc, out, _ = rs.tool([sys.executable, "-I", str(rs.USAGE_SCRIPT), "pick", "--kind", "worker",
                          "--run", a.run, "--workspace", a.worktree, "--files", ",".join(task["files"]),
                          "--agent", "codex"])
    require(not rc, "usage held, check Usage pick")
    pick = json.loads(out)
    require(pick["action"] == "start-codex" and pick["account"] and rs.start_gate(a.run, st)[0],
            "usage, pause or capacity hold")
    args = ["orchestration", "worker-start", "--run", a.run, "--spec-file", task["worker_spec_file"],
            "--task-title", title, "--worktree", "path:" + a.worktree, "--agent", "codex", "--item", str(a.item)]
    if pick.get("model"):
        args.extend(["--model", pick["model"]])
    verify(rs, st)
    st["pending_start"] = dict(item=a.item, branch=a.branch, worktree=a.worktree,
                               queue_file=a.queue_file, account=pick["account"])
    rs.save(a.run, st)
    receipt = orca(rs, *args)
    a.dispatch = receipt["dispatchId"]
    st["pending_start"].update(dispatch=a.dispatch, task_id=receipt.get("taskId"))
    rs.save(a.run, st)
    record(rs, st, a)


def record(rs, st, a):
    pending = st.get("pending_start")
    require(pending and rs.DISPATCH_RE.fullmatch(a.dispatch) and a.dispatch not in st["workers"],
            "no matching pending start")
    require(pending.get("dispatch", a.dispatch) == a.dispatch, "different dispatch")
    shown = orca(rs, "orchestration", "worker-show", "--dispatch", a.dispatch, "--full")
    worker, dispatch = shown["worker"], shown["dispatch"]
    require(dispatch["taskId"] and pending.get("task_id") in (None, dispatch["taskId"])
            and dispatch["runId"] == a.run and dispatch["id"] == worker["dispatchId"] == a.dispatch
            and worker["worktreeId"].partition("::")[2] == pending["worktree"]
            and worker["startOptions"]["agent"] == "codex", "check launch against the saved intent")
    q = Path(pending["queue_file"])
    prepared = rs.run_dir(a.run) / "specs" / q.name
    require(q.is_file() and not q.is_symlink() and rs.parse_spec(q)[1] == prepared.read_text(),
            "queue changed during launch")
    workspace(rs, st, pending["worktree"], pending["branch"])
    verify(rs, st)
    del st["pending_start"]
    pending.pop("dispatch", None)
    pending.pop("task_id", None)
    args = argparse.Namespace(run=a.run, dispatch=a.dispatch, task=dispatch["taskId"], agent="codex",
                              parent=None, pr=None, spec_file=None, **pending)
    rs.record_worker(args, st)
    rs.emit(dict(dispatch=a.dispatch, task=args.task, item=args.item))


def merge(rs, st, a):
    rs.need_pr_url(st, a.url)
    pr = st["prs"].get(a.url, {})
    latest, worker = rs.latest_worker(st, pr)
    require(pr.get("status") in (None, "waiting-checks", "waiting-coordinator", "frozen", "review-failed", "reviewing")
            and worker and latest == pr["dispatches"][-1] and worker["pr"] == a.url and worker["status"] in ("done", "idle")
            and not rs.frozen_for(st, a.url) and re.fullmatch("[0-9a-f]{40}", a.head),
            "check worker, freeze and full head")
    branch = worker["branch"]
    require(branch == pr.get("branch") and branch.lower() not in rs.PROTECTED, "wrong or protected branch")
    cwd = rs.run_dir(a.run)

    def same_head():
        _, row, _ = rs.gh_json(["pr", "view", a.url, "--json",
                                "url,state,baseRefName,headRefName,headRefOid,isCrossRepository"], cwd)
        require(row and row["url"] == a.url and row["state"] == "OPEN" and row["baseRefName"] == "main"
                and row["headRefName"] == branch and row["headRefOid"] == a.head
                and row["isCrossRepository"] is False, "PR changed, recheck before proceeding")

    same_head()
    _, checks, _ = rs.gh_json(["pr", "checks", a.url, "--json", "name,state,bucket"], cwd)
    require(isinstance(checks, list) and checks, "checks missing or unfinished")
    success = False
    for check in checks:
        require(isinstance(check["name"], str) and check["name"], "unidentified check")
        if (check["state"], check["bucket"]) == ("SUCCESS", "pass"):
            success = True
        else:
            require((check["state"], check["bucket"]) == ("SKIPPED", "skipping"), "checks not green")
    require(success, "no successful check")
    gate = Path(__file__).with_name("2026-12-06-merge-check.sh")
    rc, answer, _ = rs.tool([str(gate), a.url], cwd=cwd)
    approved = f"coordinator: a pull request into main from {branch}, run {a.run} at {a.head}"
    require(not rc and re.fullmatch(re.escape(approved) + r"(?:, with a workflow change [^\n]+)?",
                                   answer.rstrip("\n")), "merge-check did not approve this run and head")
    same_head()
    verify(rs, st)
    rc, _, _ = rs.tool(["gh", "pr", "merge", a.url, "--merge", "--match-head-commit", a.head,
                        "--subject", a.subject], cwd=cwd)
    require(not rc, "merge unconfirmed, inspect the PR before recovery")
    rs.emit({"skipped": [c["name"] for c in checks if c["state"] == "SKIPPED"], "head": a.head})


def commands(sub, rs):
    def run(a):
        try:
            with open(rs.COORD / ".chat-lock", "a") as guard, rs.Locked(a.run):
                # Serialize project registration and the Mac-wide start cap across Home bots.
                if a.action in (bind, start, record):
                    fcntl.flock(guard, fcntl.LOCK_EX)
                st = rs.load(a.run)
                require(st["run_id"] == a.run, "run id mismatch")
                check_lock(rs, st, a.token)
                if a.action != bind:
                    verify(rs, st)
                a.action(rs, st, a)
        except (ValueError, TypeError, KeyError, AttributeError, OSError):
            require(False, "incomplete evidence, inspect run state and receipts")

    for action, fields in ((bind, "bot chat repo repo-path repo-id handover-generation"),
                           (start, "item branch worktree queue-file"), (record, "dispatch"),
                           (merge, "url head subject")):
        p = sub.add_parser("home-" + action.__name__)
        p.add_argument("run")
        p.add_argument("--token", required=True)
        for key in fields.split():
            p.add_argument("--" + key, type=int if key in ("item", "repo-id", "handover-generation") else str,
                           required=True)
        if action == bind:
            p.add_argument("--previous-chat")
        p.set_defaults(fn=run, action=action)
