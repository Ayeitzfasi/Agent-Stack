"""Home-only operations of round-state. Orca supplies the caller, never a forwarded handle."""
import argparse
import fcntl
import hashlib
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
    rc, out, _ = rs.tool([os.getenv("ORCA_CLI_COMMAND") or "orca", *args, "--environment", "local", "--json"])
    reply = json.loads(out or "{}")
    if rc or reply.get("ok") is not True:
        if args[1] in ("worker-start", "run-use"):
            print("Keep the original request and follow Orca recovery. Do not retry.", file=sys.stderr)
        code = (reply.get("error") or {}).get("code", "")
        reason = code if re.fullmatch(r"[a-z_]{1,80}", code) else "unconfirmed"
        require(False, f"{args[1]} {reason}. Inspect the receipt before any recovery.")
    return reply["result"]


def identity(rs, st, route, previous=None):
    path, repo = st["repo_path"], st["repo"]
    require(Path(path).resolve() == Path(path) and (Path(path) / ".git").is_dir()
            and not (Path(path) / ".git").is_symlink()
            and rs.matches_origin(path, repo), "checkout or origin changed")
    _, info, _ = rs.gh_json(["api", "--hostname", "github.com", "repos/" + repo],
                             cwd=rs.run_dir(st["run_id"]))
    require(info and info["id"] == route["repo_id"] and info["full_name"].lower() == repo.lower(),
            "GitHub project changed")
    chats = orca(rs, "bot", "chats", *(["--all"] if previous else []))
    homes = [c for c in chats["chats"] if c["home"] is True and c["closed"] is False
             and c.get("homeOf") == "owner"]
    require(chats["bot"] == route["bot"] and len(homes) == 1 and homes[0]["self"] is True
            and homes[0]["id"] == route["chat"]
            and sum(c["self"] is True for c in chats["chats"]) == 1, "use the owner's open Home chat")
    if previous:
        old = [c for c in chats["chats"] if c["id"] == previous]
        require(len(old) == 1 and old[0]["closed"] is True and old[0]["reason"] == "ended"
                and old[0]["self"] is False, "previous Home closure unconfirmed")
    # chats.bot is a display name. The unqualified local item list identifies the caller's bot.
    here = orca(rs, "bot", "item", "list", "--here", "--limit", "1")
    bot_id = here["botId"]
    require(isinstance(bot_id, str) and bot_id.strip() and here["botName"] == route["bot"]
            and route.get("bot_id", bot_id) == bot_id, "local bot changed")
    for path in rs.COORD.glob("*/state.json"):
        if path == rs.state_path(st["run_id"]):
            continue
        other = json.loads(path.read_text())
        saved = other.get("home") or other.get("pending_bind") or {}
        require(other["repo"].lower() != repo.lower() and other["repo_path"] != st["repo_path"]
                and other.get("project_chat") != route["chat"] and saved.get("bot") != route["bot"]
                and saved.get("bot_id") != bot_id and saved.get("repo_id") != route["repo_id"],
                "another run records this project or Home")
    return bot_id


def binding(rs, run):
    current = orca(rs, "orchestration", "run-current")["runId"]
    shown = orca(rs, "orchestration", "run-show", "--id", run, "--full")["run"]
    # Chats can have a null coordinator_handle even while bound. Never infer vacancy.
    generation = shown["consumer_generation"]
    require(shown["id"] == run and shown["coordinator_handle"] is None and shown["legacy"] == 0
            and type(generation) is int and generation >= 0, "ambiguous run or incumbent")
    return current, generation


def check_lock(rs, st, token):
    lock = st.get("lock") or {}
    require(lock.get("home") and token and token == lock.get("token")
            and not rs.lock_is_stale(lock, st["settings"]), "lost or stale lock")


def verify(rs, st):
    route = st.get("home")
    require("pending_home" not in st, "Home refresh pending")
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
    route["bot_id"] = identity(rs, st, route)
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


def inventory(result, key):
    rows = result[key]
    page = result.get("page", {"hasMore": False})
    require(isinstance(rows, list) and result.get("nextCursor") is None
            and result.get("hasMore", False) is False and page["hasMore"] is False
            and page.get("nextCursor") is None and page.get("total", len(rows)) == len(rows)
            and not result.get("partialHostErrors") and not result.get("warnings"),
            "incomplete " + key + " inventory")
    return rows


def linked_item(rs, st, number):
    result = orca(rs, "bot", "item", "list", "--here", "--limit", "100")
    matches = [i for i in inventory(result, "items") if type(i["number"]) is int and i["number"] == number]
    route = st["home"]
    bot_id = route.get("bot_id") or identity(rs, st, route)
    require(number > 0 and len(matches) == 1 and result["botName"] == route["bot"]
            and matches[0]["owner"]["botId"] == result["botId"] == bot_id
            and matches[0]["chat"]["id"] == route["chat"] and matches[0]["chat"]["kind"] == "home"
            and matches[0]["status"] in ("planned", "in_progress", "waiting"), "check the linked Home item")


def workers(rs, st, active=False):
    run = st["run_id"]
    result = orca(rs, "orchestration", "worker-list", "--run", run, "--full", "--limit", "100",
                  *(["--terminal-state", "active"] if active else []))
    rows = inventory(result, "workers")
    require(result["scope"] == dict(run=run, source="flag") and result["page"]["total"] == len(rows)
            and len({w["dispatchId"] for w in rows}) == len(rows)
            and all(w["runId"] == run and w["dispatchId"] in st["workers"]
                    and w["terminalState"] == ("active" if active else "released")
                    and (active or w["dispatchStatus"] in rs.SETTLED_DISPATCH) for w in rows),
            "wrong run, unsettled worker or unrecorded start")
    return len(rows)


def quiet(rs, st, route, previous=None):
    run = st["run_id"]
    require(not any(k.startswith("pending_") and k != "pending_home" for k in st)
            and all(w["status"] in ("idle", "released") for w in st["workers"].values())
            and all(p["status"] in rs.SETTLED_PR for p in st["prs"].values())
            and not rs.REVIEW_LOCK.exists() and not any(rs.BASE.glob(f"review-{run}-*.lock")),
            "finish launches, workers, reviews and merges first")
    workers(rs, st)
    listing = orca(rs, "automations", "list")
    for job in inventory(listing, "automations"):
        if job["enabled"] is False and job["id"] not in listing.get("firedWaits", []):
            continue
        target = (job.get("bot") or {}).get("botId")
        require(target and target != route["bot_id"] and run not in json.dumps(job)
                and st["repo_path"] not in json.dumps(job), "cannot exclude a competing schedule")
    # Check unread deliveries as well as reports already delivered beyond the saved cursor.
    peek = orca(rs, "orchestration", "check", "--run", run, "--peek")
    require(peek["messages"] == [] and not peek.get("deliveryId") and not peek.get("legacyCompatibility"),
            "pending delivery")

    def inbox(address):
        rows = orca(rs, "orchestration", "inbox", "--terminal", address, "--full",
                    "--limit", str(rs.INBOX_LIMIT))["messages"]
        require(isinstance(rows, list) and len(rows) < rs.INBOX_LIMIT
                and all(m["to_handle"] == address and m["read"] == 1 for m in rows),
                "unread or incomplete mailbox")
        return rows

    require(all(m["sequence"] <= st["cursor"] for m in inbox("run:" + run)), "checkpoint mail first")
    notices = inbox("orca_session_id:" + route["chat"])
    if previous:
        # Only Orca's replacement receipt, never an instruction in the message body.
        proofs = [rs.payload_of(m) for m in notices if m["from_handle"] == "orca:side-chat"
                  and m["type"] == "status" and m["id"].startswith("msg_sidehandover_")]
        require(len(proofs) == 1 and proofs[0]["reason"] == "replaced"
                and proofs[0]["sideChatHandover"] == previous and proofs[0]["botId"] == route["bot_id"]
                and proofs[0]["runIds"] == [run] and proofs[0]["dispatchIds"] == []
                and proofs[0]["automationIds"] == [], "no matching native Home handover")


def refresh(rs, st, a):
    old = st["home"]
    require(a.owner_approved and a.previous_chat and a.previous_chat == st["project_chat"] == old["chat"]
            and a.handover_generation == old["generation"] and a.bot_id == old.get("bot_id", a.bot_id),
            "need direct owner approval for this bot, Home and generation")
    # The incumbent must unlock normally. Only the two file locks span a successor's single write.
    preparing = a.stage == "checkpoint"
    if preparing:
        check_lock(rs, st, a.token)
        require("pending_home" not in st, "Home refresh already pending")
    else:
        require(st["lock"] is None and not a.token, "round lock still held")
    saved = {k: v for k, v in st.items() if k not in ("pending_home", "last_round", "lock")}
    digest = hashlib.sha256(json.dumps(saved, sort_keys=True).encode()).hexdigest()
    checkpoint = dict(bot_id=a.bot_id, chat=a.previous_chat, generation=a.handover_generation, digest=digest)
    require(preparing or st.get("pending_home") == checkpoint, "checkpoint missing or changed")
    route = dict(old, bot_id=a.bot_id)
    previous = None
    if a.stage == "finish":
        require(a.chat and a.chat != a.previous_chat, "name the successor Home")
        previous = a.previous_chat
        route.update(chat=a.chat, generation=a.handover_generation + 1)
    else:
        require(not a.chat, "only a successor names a new Home")
    identity(rs, st, route, previous)
    expected = (a.run, route["generation"])
    require(binding(rs, a.run) == expected, "Orca has not confirmed the expected owner and generation")
    if a.stage != "cancel":
        quiet(rs, st, route, previous)
    identity(rs, st, route, previous)
    require(binding(rs, a.run) == expected and rs.load(a.run) == st, "ownership or state changed")
    if preparing:
        check_lock(rs, st, a.token)
        st["pending_home"] = checkpoint
    else:
        del st["pending_home"]
        if previous:
            st.update(home=route, project_chat=a.chat)
    rs.save(a.run, st)
    print("Home refresh " + a.stage + " confirmed.")


def parent(rs, st, a):
    """Resolve the verified Home chat to its local folder even when cwd is the project."""
    if rs.profile_choice("loop.workspaceParent", ("home", "none"), "home") == "none":
        print(json.dumps(["--no-parent"]))
        return
    chat = st["home"]["chat"]
    places = orca(rs, "agent", "show", "orca_session_id:" + chat)["places"]
    require(len(places) == 1 and places[0]["orcaSessionId"] == chat and places[0]["kind"] == "chat"
            and places[0]["hostId"] == "local" and re.fullmatch(r"folder:[\w-]{1,100}", places[0]["worktreeId"]),
            "cannot identify the local Home folder")
    print(json.dumps(["--parent-worktree", places[0]["worktreeId"]]))


def start(rs, st, a):
    require(not st.get("pending_start"), "reconcile the previous launch first")
    linked_item(rs, st, a.item)
    workspace(rs, st, a.worktree, a.branch)
    a.live = workers(rs, st, active=True)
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
    model = pick.get("model")
    effort, why = "account default", "no model selected"
    usage = rs.load_usage()
    if model:
        asked = st["settings"].get("effort")
        # A project that chose high already supplied the reason for decision 56.
        reason = "project setting" if asked == "high" else None
        effort, why = usage.start_effort(task["files"], 0, reason, asked)
        require(effort is not None, why)
        args.extend(["--model", model, "--effort", effort])
    verify(rs, st)
    st["pending_start"] = dict(item=a.item, branch=a.branch, worktree=a.worktree,
                               queue_file=a.queue_file, account=pick["account"], model=model,
                               effort=effort, effort_reason=why)
    rs.save(a.run, st)
    usage.close_fresh_shell(a.worktree, a.fresh_shell, os.getenv("ORCA_CLI_COMMAND") or "orca")
    receipt = orca(rs, *args)
    a.dispatch = receipt["dispatchId"]
    st["pending_start"].update(dispatch=a.dispatch, task_id=receipt.get("taskId"))
    rs.save(a.run, st)
    record(rs, st, a)


def record(rs, st, a):
    pending = st.get("pending_start")
    require(pending and rs.DISPATCH_RE.fullmatch(a.dispatch), "no matching pending start")
    require(pending.get("dispatch", a.dispatch) == a.dispatch, "different dispatch")
    shown = orca(rs, "orchestration", "worker-show", "--dispatch", a.dispatch, "--full")
    worker, dispatch = shown["worker"], shown["dispatch"]
    require(dispatch["taskId"] and pending.get("task_id") in (None, dispatch["taskId"])
            and dispatch["runId"] == a.run and dispatch["id"] == worker["dispatchId"] == a.dispatch
            and worker["worktreeId"].partition("::")[2] == pending["worktree"]
            and worker["startOptions"]["agent"] == "codex", "check launch against the saved intent")
    if pending.get("model"):
        effective = worker["startOptions"]["launch"]["effective"]
        require(effective.get("model") == pending["model"] and effective.get("effort") == pending["effort"],
                "check the effective model and effort against the saved start")
    q = Path(pending["queue_file"])
    prepared = rs.run_dir(a.run) / "specs" / q.name
    # record_worker moves the queue file and saves State. Keep the intent in that
    # save so home-record can finish the same dispatch after an interruption.
    registered = st["workers"].get(a.dispatch)
    if registered is not None:
        require(pending.get("dispatch") == a.dispatch and pending.get("task_id") == dispatch["taskId"]
                and registered["task_id"] == dispatch["taskId"] and registered["agent"] == "codex"
                and all(registered[k] == pending[k] for k in ("branch", "worktree", "item", "account"))
                and "effort" not in registered, "check the interrupted registration")
        q = q.parent / "started" / q.name
    require(q.is_file() and not q.is_symlink() and rs.parse_spec(q)[1] == prepared.read_text(),
            "queue changed during launch")
    workspace(rs, st, pending["worktree"], pending["branch"])
    verify(rs, st)
    if registered is None:
        pending.update(dispatch=a.dispatch, task_id=dispatch["taskId"])
        args = argparse.Namespace(run=a.run, task=dispatch["taskId"], agent="codex",
                                  parent=None, pr=None, spec_file=None, **pending)
        rs.record_worker(args, st)
    # Starts saved by older versions never passed an effort flag.
    effort = pending.get("effort", "account default")
    st["workers"][a.dispatch].update(effort=effort, effort_reason=pending.get("effort_reason", "legacy start"))
    del st["pending_start"]
    rs.save(a.run, st)
    rs.emit(dict(dispatch=a.dispatch, task=dispatch["taskId"], item=pending["item"], effort=effort))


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
                                "url,state,baseRefName,headRefName,headRefOid,isCrossRepository,isDraft"], cwd)
        # A draft is the worker's own reviews still running (decision 122): never merged.
        require(not row or row.get("isDraft") is False, "the pull request is a draft, wait until the worker marks it ready")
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
                if a.action in (bind, start, record, refresh):
                    fcntl.flock(guard, fcntl.LOCK_EX)
                st = rs.load(a.run)
                require(st["run_id"] == a.run, "run id mismatch")
                if a.action == refresh:
                    return refresh(rs, st, a)
                check_lock(rs, st, a.token)
                if a.action != bind:
                    verify(rs, st)
                a.action(rs, st, a)
        except (ValueError, TypeError, KeyError, AttributeError, OSError):
            require(False, "incomplete evidence, inspect run state and receipts")

    p = sub.add_parser("home-refresh")
    p.add_argument("run")
    p.add_argument("stage", choices=("checkpoint", "finish", "cancel"))
    p.add_argument("--owner-approved", action="store_true")
    p.add_argument("--bot-id", required=True)
    p.add_argument("--previous-chat", required=True)
    p.add_argument("--handover-generation", type=int, required=True)
    p.add_argument("--chat")
    p.add_argument("--token")
    p.set_defaults(fn=run, action=refresh)

    for action, fields in ((bind, "bot chat repo repo-path repo-id handover-generation"),
                           (parent, ""),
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
        if action == start:
            p.add_argument("--fresh-shell", help="initial handle from a new local workspace with setup skipped")
        p.set_defaults(fn=run, action=action)
