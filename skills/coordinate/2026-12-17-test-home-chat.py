"""Fake local GitHub and Orca. Never contact a run, even on a failed assertion."""
import contextlib
import importlib.util
import io
import json
import os
import runpy
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, patch

HERE = Path(__file__).resolve().parent
ROOT = Path.cwd()
STATE = HERE / "2026-12-06-round-state.py"
RUN = "run_stub01"
FILE = ROOT / "zeroe/coordinator" / RUN / "state.json"


def command(*args):
    return subprocess.run(args, text=True, capture_output=True)


STUB = ROOT / "stub"
REPO = "Example/demo-repo"
QUEUE = FILE.parent / "queue/004-farewell.md"
BRANCH = "session-42-ex1-farewell"
WS = STUB / "workspaces/farewell"
LOCK = ("lock", RUN, "--holder", "Home", "--home")
BIND = ("home-bind", RUN, "--repo", REPO, "--repo-id", "42", "--repo-path", str(ROOT / "repo"),
        "--bot", "demo", "--chat", "home", "--handover-generation", "7", "--previous-chat", "old")
REFRESH = ("home-refresh", RUN, "--bot-id", "bot_demo", "--previous-chat", "home",
           "--handover-generation", "8", "--owner-approved")
FINISH = (*REFRESH, "finish", "--chat", "next")
START = ("home-start", RUN, "--item", "9", "--queue-file", str(QUEUE), "--branch", BRANCH, "--worktree", str(WS))


def read(file=FILE):
    return json.loads(file.read_text())


def write(data, path=FILE):
    path.write_text(json.dumps(data))


def pick_worker(usage, state):
    plan = usage.plan_reading(dict(session=dict(usedPercent=10)), credits_allowed=False)
    with patch.object(usage, "accounts", return_value=[]), \
            patch.object(usage, "picked_codex_home", return_value=(STUB / "fixture/home", None)):
        return usage.pick(dict(codex=plan), "worker", ["farewell.txt"], run=(state, None), agent="codex")


class WorkerWorkspace(unittest.TestCase):
    """Run from the checkout too, without the coordinate suite's fake Git and Orca."""
    def setUp(self):
        self.state = SimpleNamespace(**runpy.run_path(str(STATE)))
        self.home = runpy.run_path(str(HERE / "2026-12-17-home-chat.py"))
        self.usage = self.state.load_usage()
        self.handle = "term_fresh"
        self.prompt = "demo@host farewell %"
        self.tree = dict(id="repo::" + str(WS), path=str(WS), createdAt=int(time.time() * 1000),
                         cliProvenance=dict(kind="created-by-cli"), branch="refs/heads/" + BRANCH,
                         isMainWorktree=False, hostId="local")
        self.shell = dict(handle=self.handle, worktreeId=self.tree["id"], worktreePath=str(WS),
                          branch=self.tree["branch"], connected=True, writable=True, orphaned=False,
                          executionHostId="local", verdict="live", lastOutputAt=self.tree["createdAt"],
                          title=WS.name, preview=self.prompt)
        self.inventory = dict(terminals=[self.shell], totalCount=1, truncated=False)
        self.stream = dict(handle=self.handle, source="stream", status="running", tail=[self.prompt],
                           truncated=False, limited=False, oldestCursor="0", latestCursor="0")
        self.screen = dict(self.stream, source="screen")
        self.current = dict(worktreeId=self.tree["id"], createdAt=self.tree["createdAt"], hostId="local",
                            lastActivityAt=self.tree["createdAt"], lastOutputAt=self.shell["lastOutputAt"],
                            isActive=False, agents=[], liveTerminalCount=1, unverifiableTerminalCount=0)
        self.calls, self.failure = [], None
        self.usage.orca_call = self.orca

    def test_run_codex_settings(self):
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, ZEROE_AGENTIC_DIR=folder):
            setter = (sys.executable, "-I", STATE, "set-codex", RUN)
            missing = command(*setter, "effort=high")
            self.assertEqual(missing.returncode, 2)
            self.assertIn("/coordinate init", missing.stderr)
            self.assertNotIn(folder, missing.stderr)
            file = Path(folder) / "coordinator" / RUN / "state.json"
            file.parent.mkdir(parents=True)
            write(dict(settings=dict(effort="medium", model="review-model")), file)
            result = command(*setter, "codex_model=gpt-6.3-astra", "effort=high")
            self.assertEqual(result.returncode, 0, result.stderr)
            saved = read(file)
            self.assertEqual(saved["settings"], dict(codex_model="gpt-6.3-astra", effort="high", model="review-model"))
            picked = pick_worker(self.usage, saved)
            self.assertEqual((picked["action"], picked["model"]), ("start-codex", "gpt-6.3-astra"))
            for key, bad, other in (("codex_model", "--option", "effort=medium"),
                                    ("codex_model", "x" * 81, "effort=medium"),
                                    ("effort", "low", "codex_model=another")):
                with self.subTest(bad=bad):
                    result = command(*setter, other, key + "=" + bad)
                    self.assertEqual(result.returncode, 2)
                    self.assertIn(key, result.stderr)
                    self.assertEqual(read(file), saved)
            result = command(*setter, "effort=medium")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(read(file)["settings"], dict(saved["settings"], effort="medium"))

    def test_workspace_parent(self):
        place = dict(kind="chat", orcaSessionId="home", hostId="local", worktreeId="folder:home")
        lookup = Mock(return_value=dict(places=[place]))
        parent = self.home["parent"]
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, ZEROE_AGENTIC_DIR=folder), \
                patch.dict(parent.__globals__, orca=lookup):
            for loop, expected in (({}, ["--parent-worktree", "folder:home"]),
                                   (dict(workspaceParent="none"), ["--no-parent"]),
                                   (dict(workspaceParent="other"), ["--parent-worktree", "folder:home"])):
                write(dict(loop=loop), Path(folder) / "profile.json")
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    parent(self.state, dict(home=dict(chat="home")), None)
                self.assertEqual(json.loads(out.getvalue()), expected)
            self.assertEqual(lookup.call_count, 2)
            lookup.assert_called_with(self.state, "agent", "show", "orca_session_id:home")
            place["orcaSessionId"] = "other"
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
                parent(self.state, dict(home=dict(chat="home")), None)

    def orca(self, args, **kwargs):
        self.calls.append(args[1])
        if args[1] in ("read", "close"):
            self.assertEqual(args[2:4], ["--terminal", self.handle])
            self.assertNotIn("--all", args)
            self.assertNotIn("--tab", args)
        if args[1] == self.failure:
            return 1, "private failure"
        view = self.screen if "--screen" in args else self.stream
        result = dict(show=dict(worktree=self.tree), list=self.inventory, read=dict(terminal=view),
                      ps=dict(worktrees=[self.current], truncated=False),
                      close={}, create=dict(terminal=dict(handle="term_worker")))[args[1]]
        return 0, json.dumps(dict(ok=True, result=result))

    def claude(self, *flags):
        err = io.StringIO()
        with patch.object(self.usage, "account_claude", return_value=(str(WS), "claude")), \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(err):
            self.assertEqual(self.usage.main(["start-terminal", "--account", "demo", "--workspace", str(WS),
                                              "--title", "worker", "--model", "claude-demo", *flags]), 0)
        self.assertEqual(self.calls[-1], "create")
        return err.getvalue()

    def test_claude_closes_only_original_shell_before_start(self):
        self.claude("--fresh-shell", self.handle)
        self.assertEqual(self.calls, ["show", "list", "read", "read", "ps", "close", "create"])

    def test_reuse_and_fix_leave_terminals_alone(self):
        self.claude()
        self.claude("--fresh-shell", self.handle, "--fix-round", "1")
        self.assertEqual(self.calls, ["create", "create"])

    def test_keep_unproven_shell(self):
        for row, change in (
                (self.tree, dict(createdAt=1)), (self.tree, dict(isMainWorktree=True)),
                (self.tree, dict(createdAt=None)), (self.shell, dict(lastOutputAt=self.tree["createdAt"] + 9000)),
                (self.shell, dict(handle="term_replacement")), (self.shell, dict(agentIdentity="claude")),
                (self.shell, dict(worktreePath="/other")), (self.shell, dict(title="setup")),
                (self.inventory, dict(terminals=[self.shell, self.shell])), (self.inventory, dict(truncated=True)),
                (self.stream, dict(tail=["setup", self.prompt])), (self.stream, dict(tail=[self.prompt + " git"])),
                (self.screen, dict(tail=[self.prompt + " typing"])),
                (self.current, dict(isActive=True)), (self.current, dict(agents=[{}])),
                (self.current, dict(lastOutputAt=self.shell["lastOutputAt"] + 1)),
                (self.stream, dict(tail=[])), (self.stream, dict(limited=True)), (self.stream, dict(latestCursor="4"))):
            with self.subTest(change=change), patch.dict(row, change):
                self.claude("--fresh-shell", self.handle)
                self.assertNotIn("close", self.calls)

    def test_close_failure_warns_and_starts(self):
        self.failure = "close"
        err = self.claude("--fresh-shell", self.handle)
        self.assertIn("could not close", err)
        self.assertNotIn("private failure", err)
        self.assertEqual(self.calls[-2:], ["close", "create"])

    def test_home_closes_before_supervised_start(self):
        start = self.home["start"]
        rs = Mock(PROTECTED=set(), USAGE_SCRIPT="usage")
        rs.load_usage.return_value = self.usage
        rs.ready.return_value = dict(start=[dict(queue_file=str(QUEUE), branch=BRANCH, title="demo",
                                                 files=["demo"], worker_spec_file="spec")])
        rs.tool.return_value = 0, json.dumps(dict(action="start-codex", account="demo")), ""
        rs.start_gate.return_value = True, ""
        args = SimpleNamespace(item=9, run=RUN, branch=BRANCH, worktree=str(WS),
                               queue_file=str(QUEUE), fresh_shell=self.handle)

        def launch(*args):
            self.calls.append(args[2])
            return dict(dispatchId="ctx_demo")

        with patch.dict(start.__globals__, linked_item=Mock(), workspace=Mock(), workers=Mock(),
                        verify=Mock(), record=Mock(), orca=launch):
            for occupied, failure in ((False, None), (True, None), (False, "close")):
                self.calls.clear()
                self.current["isActive"], self.failure = occupied, failure
                err = io.StringIO()
                with contextlib.redirect_stderr(err):
                    start(rs, dict(workers={}, settings=dict(branch_style="plain")), args)
                self.assertEqual(self.calls[-1], "worker-start")
                self.assertEqual(self.calls.count("close"), 0 if occupied else 1)
                self.assertEqual("could not close" in err.getvalue(), bool(failure))


class Home(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if ROOT == HERE.parents[1]:
            raise unittest.SkipTest("Home integration tests require test-home-chat-loop.sh's isolated world")
        assert os.environ["ZEROE_AGENTIC_DIR"] == str(ROOT / "zeroe")
        for name in ("gh", "orca"):
            assert shutil.which(name) == str(ROOT / "bin" / name)
        spec = importlib.util.spec_from_file_location("state", STATE)
        cls.rs = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = cls.rs
        spec.loader.exec_module(cls.rs)
        cls.original = read()
        cls.pr = read(STUB / "pr-14.json")
        cls.original["project_chat"] = "old"
        cls.original["settings"].update(workspaces_root=str(WS.parent), branch_style="ledger", max_workers=4)
        write({"memory_floor_percent": 0}, ROOT / "zeroe/settings.json")
        assert command("git", "-C", ROOT / "repo", "remote", "set-url", "origin",
                       "https://github.com/" + REPO + ".git").returncode == 0
        assert command("orca", "worktree", "create", "--repo", "path:" + str(ROOT / "repo"),
                       "--name", "farewell", "--branch", BRANCH, "--base-branch", "origin/main",
                       "--parent-worktree", "folder:home", "--setup", "skip", "--json").returncode == 0
        (ROOT / "zeroe/ledger").mkdir()
        cls.reservation = ROOT / "zeroe/ledger/Example-demo-repo.json"
        cls.ready = QUEUE.read_text().replace("title:", "branch: EX-1/farewell\ntitle:")

    def setUp(self):
        write(self.original)
        write(self.pr, STUB / "pr-14.json")
        write({"reservations": [{"branch": BRANCH, "session": 42, "state": "reserved"}]}, self.reservation)
        started = QUEUE.parent / "started" / QUEUE.name
        if started.exists():
            started.rename(QUEUE)
        QUEUE.write_text(self.ready)
        self.current, self.generation, self.handle = None, 7, None
        self.refuse, self.self_chat, self.repo_id = None, True, 42
        self.item, self.usage, self.moved, self.calls = 9, True, False, []
        self.effective = {}
        self.chat = dict(id="home", home=True, closed=False, homeOf="owner", self=True)
        self.old = dict(id="home", home=False, closed=True, reason="ended", self=False)
        self.link = dict(owner=dict(botId="bot_demo"), chat=dict(id="home", kind="home"), status="in_progress")
        self.items = dict(botId="bot_demo", botName="demo")
        self.workers = dict(scope=dict(run=RUN, source="flag"), workers=[],
                            page=dict(limit=100, total=0, hasMore=False, nextCursor=None))
        self.proof = dict(reason="replaced", sideChatHandover="home", botId="bot_demo",
                          runIds=[RUN], dispatchIds=[], automationIds=[], itemNumbers=[])
        self.peek, self.jobs, self.mail = dict(messages=[]), [], []
        self.real = self.rs.tool
        mock = patch.object(self.rs, "tool", self.fake)
        mock.start()
        self.addCleanup(mock.stop)

    def fake(self, args, **kw):
        self.calls.append(args)
        if args[0] == "gh" and args[1] == "api":
            return 0, json.dumps(dict(id=self.repo_id, full_name=REPO)), ""
        if args[0] == sys.executable and args[2] == str(self.rs.USAGE_SCRIPT):
            self.assertEqual(args[-2:], ["--agent", "codex"])
            pick = pick_worker(self.rs.load_usage(), read())
            return (0 if self.usage else 4), json.dumps(pick), ""
        if args[0] != os.environ["ORCA_CLI_COMMAND"]:
            if self.moved and args[1:3] == ["pr", "checks"]:
                write(dict(self.pr, headRefOid="b" * 40), STUB / "pr-14.json")
            return self.real(args, **kw)
        self.assertEqual(args[-3:], ["--environment", "local", "--json"])
        op = args[2]
        if op == self.refuse:
            return 1, '{"ok":false,"error":{"code":"consumer_fenced"}}', ""
        if op == "run-use":
            self.assertEqual(args[3:], ["--id", RUN, "--environment", "local", "--json"])
            self.current, self.generation = RUN, 8
        if op == "worker-start":
            self.assertIn("--spec-file", args)
            self.assertEqual(args[args.index("--worktree") + 1], "path:" + str(WS))
            self.assertEqual(args[args.index("--item") + 1], "9")
            self.assertIn("Session 42: Add the farewell file", args)
            self.effective = {key[2:]: args[args.index(key) + 1] for key in ("--model", "--effort") if key in args}
            self.effective.setdefault("effort", "medium")
        messages = self.mail
        if op == "inbox" and args[4] == "orca_session_id:next":
            messages = [dict(id="msg_sidehandover_fixture", from_handle="orca:side-chat", to_handle=args[4],
                             type="status", read=1, payload=json.dumps(self.proof))]
        if op == "worker-list":
            self.assertIn("--full", args)
        result = {
            "chats": dict(bot="demo", chats=[dict(self.chat, self=self.self_chat)] +
                          ([self.old] if "--all" in args else [])),
            "item": dict(self.items, items=[dict(self.link, number=self.item)]),
            "list": dict(automations=self.jobs),
            "check": self.peek, "inbox": dict(messages=messages),
            "run-current": dict(runId=self.current),
            "run-show": dict(run=dict(id=RUN, consumer_generation=self.generation,
                                      coordinator_handle=self.handle, legacy=0)),
            "run-use": {}, "worker-list": self.workers,
            "worker-start": dict(dispatchId="ctx_home", taskId="task_home"),
            "worker-show": dict(worker=dict(dispatchId="ctx_home", worktreeId="demo::" + str(WS),
                                            startOptions=dict(agent="codex", launch=dict(effective=self.effective))),
                                dispatch=dict(id="ctx_home", taskId="task_home", runId=RUN)),
        }[op]
        return 0, json.dumps(dict(ok=True, result=result)), ""

    def call(self, *args, code=0):
        out = io.StringIO()
        with patch.object(sys, "argv", [str(STATE), *args]), contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            try:
                self.rs.main()
                actual = 0
            except SystemExit as e:
                actual = e.code
        self.assertEqual(actual, code, out.getvalue())
        return out.getvalue()

    def lock(self):
        self.token = ("--token", json.loads(self.call(*LOCK))["token"])

    def bound(self):
        self.lock()
        self.call(*BIND, *self.token)

    def count(self, op):
        return sum(op in call for call in self.calls)

    def test_takeover_resume_and_mail(self):
        self.bound()
        self.assertEqual(self.count("run-use"), 1)
        self.call(*LOCK, code=3)
        rows = json.loads(self.call("messages", RUN))["messages"]
        self.assertIn(("worker_done", "ctx_w2"), [(m["type"], m["dispatch_id"]) for m in rows])
        self.call("cursor", RUN, "--to", "7", *self.token)
        self.call("unlock", RUN, *self.token)
        self.call("lock", RUN, "--holder", "terminal", code=3)
        old = self.token
        self.lock()
        rows = json.loads(self.call("messages", RUN))["messages"]
        self.assertEqual(rows[0]["dispatch_id"], "ctx_w3")
        self.assertTrue(all(m["sequence"] > 7 for m in rows))
        self.call("cursor", RUN, "--to", "8", *old, code=3)
        self.assertEqual(read()["cursor"], 7)
        self.assertEqual(self.count("run-use"), 1)
        self.generation += 1
        self.call("heartbeat", RUN, *self.token, code=3)
        self.call("cursor", RUN, "--to", "8", *self.token, code=3)
        self.assertEqual(read()["cursor"], 7)

    def test_already_bound(self):
        self.current = RUN
        self.bound()
        self.assertEqual(self.count("run-use"), 0)

    def test_ambiguous_or_changed(self):
        self.lock()
        for field, wrong in (("current", "other"), ("handle", "term_other"), ("generation", 9),
                             ("self_chat", False), ("repo_id", 404), ("refuse", "run-current")):
            with self.subTest(field=field), patch.object(self, field, wrong):
                self.call(*BIND, *self.token, code=3)
        self.assertEqual(self.count("run-use"), 0)
        self.assertEqual(read()["project_chat"], "old")

    def test_other_run_holds_project(self):
        self.lock()
        other = FILE.parent.parent / "run_other/state.json"
        other.parent.mkdir()
        write(dict(self.original, run_id="run_other"), other)
        self.addCleanup(other.unlink)
        self.call(*BIND, *self.token, code=3)
        self.assertEqual(self.count("run-use"), 0)

    def test_bind_refused(self):
        self.lock()
        self.refuse = "run-use"
        self.call(*BIND, *self.token, code=3)
        self.call(*BIND, *self.token, code=3)
        self.assertEqual(self.count("run-use"), 1)
        self.assertNotIn("home", read())

    def settled(self):
        self.bound()
        st = read()
        st["cursor"] = 10
        st["settings"]["paused"] = True
        for worker in st["workers"].values():
            worker["status"] = "released"
        st["workers"]["ctx_w2"].update(item=9, pr=self.pr["url"], status="idle")
        st["prs"][self.pr["url"]] = dict(status="frozen", dispatches=["ctx_w2"], fix_rounds=1)
        write(st)
        self.workers["workers"] = [dict(runId=RUN, dispatchId=d, terminalState="released",
                                        dispatchStatus="completed") for d in st["workers"]]
        self.workers["page"]["total"] = len(st["workers"])

    def checkpoint(self):
        self.settled()
        self.call(*REFRESH, "checkpoint", *self.token)
        self.call("unlock", RUN, *self.token)

    def successor(self):
        self.chat["id"] = "next"
        self.generation = 9

    def test_native_refresh_preserves_checkpoint(self):
        self.checkpoint()
        before = read()
        queue, reservations = QUEUE.read_bytes(), self.reservation.read_bytes()
        self.call(*LOCK, code=3)
        self.successor()
        self.call(*LOCK, code=3)
        self.call(*FINISH)
        del before["pending_home"]
        before["home"].update(chat="next", generation=9)
        before["project_chat"] = "next"
        self.assertEqual(read(), before)
        self.assertEqual((QUEUE.read_bytes(), self.reservation.read_bytes()), (queue, reservations))
        self.call(*FINISH, code=3)
        self.lock()
        self.call("heartbeat", RUN, *self.token)
        self.assertEqual(self.count("run-use"), 1)

    def test_refresh_needs_incumbent_and_owner(self):
        self.settled()
        self.call(*REFRESH[:-1], "checkpoint", *self.token, code=3)
        self.call(*REFRESH, "checkpoint", "--token", "wrong", code=3)
        for target, changes in ((self.chat, dict(id="other")), (self.chat, dict(homeOf="teammate")),
                                (self.items, dict(botId="different"))):
            with patch.dict(target, changes):
                self.call(*REFRESH, "checkpoint", *self.token, code=3)
        self.assertNotIn("pending_home", read())
        self.call("unlock", RUN, *self.token)
        self.successor()
        self.call(*FINISH, code=3)

    def test_busy_checkpoint(self):
        self.settled()
        original = read()
        for bad in (dict(pending_start={}), dict(pending_delivery=True),
                    dict(workers=dict(ctx_w1=dict(status="running"))),
                    dict(prs={"pr": dict(status="reviewing")}), dict(prs={"pr": dict(status="fixing")})):
            write(dict(original, **bad))
            self.call(*REFRESH, "checkpoint", *self.token, code=3)
        write(original)
        self.jobs = [dict(id="wait", enabled=True, bot=dict(botId="bot_demo"))]
        self.call(*REFRESH, "checkpoint", *self.token, code=3)
        self.jobs = []
        self.mail = [dict(sequence=11, read=1, to_handle="run:" + RUN)]
        self.call(*REFRESH, "checkpoint", *self.token, code=3)
        self.assertEqual(read(), original)

    def test_interrupted_refresh(self):
        self.settled()
        self.call(*REFRESH, "checkpoint", *self.token)
        self.call(*FINISH, code=3)
        self.call("heartbeat", RUN, *self.token, code=3)
        self.call("unlock", RUN, *self.token)
        self.call(*REFRESH, "cancel")
        self.lock()
        self.assertNotIn("pending_home", read())

    def test_unrelated_or_competing_successor(self):
        self.checkpoint()
        self.successor()
        before = read()
        for target, changes in ((self.chat, dict(homeOf="teammate")), (self.old, dict(closed=False)),
                                (self.old, dict(reason="unverifiable")), (self.items, dict(botId="copy")),
                                (self.proof, dict(sideChatHandover="other")), (self.proof, dict(runIds=[])),
                                (self.peek, dict(deliveryId="delivery")),
                                (self.workers["workers"][0], dict(terminalState="active"))):
            with patch.dict(target, changes):
                self.call(*FINISH, code=3)
        for field, wrong in (("generation", 10), ("generation", 8), ("current", None), ("current", "other"),
                             ("self_chat", False), ("repo_id", 44), ("refuse", "inbox")):
            with patch.object(self, field, wrong):
                self.call(*FINISH, code=3)
        self.assertEqual(read(), before)
        write(dict(before, cursor=11))
        self.call(*FINISH, code=3)
        self.assertEqual(self.count("run-use"), 1)

    def test_refresh_rechecks_ownership(self):
        self.checkpoint()
        self.successor()
        def race(args, **kw):
            if "inbox" in args:
                self.generation += 1
            return self.fake(args, **kw)
        with patch.object(self.rs, "tool", race):
            self.call(*FINISH, code=3)
        self.assertEqual(read()["project_chat"], "home")

    def test_inventory_scope_and_pagination(self):
        self.bound()
        for target, changes in ((self.link, dict(status="in-progress")), (self.link, dict(status="done")),
                                (self.link, dict(owner=dict(botId="copy"))),
                                (self.link, dict(chat=dict(id="other", kind="home"))),
                                (self.items, dict(nextCursor="1780000000000:2")),
                                (self.items, dict(page=dict(hasMore=True))),
                                (self.workers, dict(scope=dict(source="all"))),
                                (self.workers, dict(nextCursor="cursor")),
                                (self.workers, dict(partialHostErrors=[dict(code="offline")])),
                                (self.workers["page"], dict(hasMore=True)),
                                (self.workers["page"], dict(nextCursor="cursor")),
                                (self.workers["page"], dict(total=1))):
            with self.subTest(changes=changes), patch.dict(target, changes):
                self.call(*START, *self.token, code=3)
        self.assertEqual(self.count("worker-start"), 0)

    def test_complete_scoped_worker_inventory(self):
        self.bound()
        self.workers["workers"] = [dict(runId=RUN, dispatchId="ctx_w1", terminalState="active")]
        self.workers["page"]["total"] = 1
        for changes in (dict(runId="wrong"), dict(dispatchId="ctx_unknown"), dict(terminalState="retained")):
            with patch.dict(self.workers["workers"][0], changes):
                self.call(*START, *self.token, code=3)
        self.link["status"] = "planned"
        self.call(*START, *self.token)
        self.assertEqual(self.count("worker-start"), 1)

    def test_start(self):
        self.bound()
        receipt = json.loads(self.call(*START, *self.token))
        worker = read()["workers"]["ctx_home"]
        self.assertEqual((worker["item"], worker["task_id"], worker["files"]), (9, "task_home", ["farewell.txt"]))
        self.assertEqual((receipt["effort"], worker["effort"]), ("account default", "account default"))
        for flag in ("--model", "--effort"):
            self.assertEqual(self.count(flag), 0)
        self.call(*START, *self.token, code=3)
        self.assertEqual(self.count("worker-start"), 1)

    def selected_start(self, effort):
        self.bound()
        self.call("set-codex", RUN, "codex_model=fixture-model", "effort=" + effort)

    def check_effort(self, expected):
        receipt = json.loads(self.call(*START, *self.token))
        start = next(args for args in self.calls if "worker-start" in args)
        self.assertEqual(start[start.index("--model") + 1], "fixture-model")
        self.assertEqual(start[start.index("--effort") + 1], expected)
        self.assertEqual(receipt["effort"], expected)
        self.assertEqual(read()["workers"][receipt["dispatch"]]["effort"], expected)

    def test_project_high_overrides_account_medium(self):
        self.selected_start("high")
        self.check_effort("high")

    def test_project_medium(self):
        self.selected_start("medium")
        self.check_effort("medium")

    def test_rules_raise_project_medium(self):
        self.selected_start("medium")
        QUEUE.write_text(self.ready.replace("files: farewell.txt", "files: CLAUDE.md"))
        self.check_effort("high")
        self.assertIn("rules task", read()["workers"]["ctx_home"]["effort_reason"])

    def test_bad_effort_held_before_launch(self):
        self.selected_start("medium")
        st = read()
        st["settings"]["effort"] = "--bad"
        write(st)
        self.assertIn("effort must be medium or high", self.call(*START, *self.token, code=3))
        self.assertEqual(self.count("worker-start"), 0)
        self.assertNotIn("pending_start", read())
        self.assertTrue(QUEUE.is_file())

    def test_start_held(self):
        self.bound()
        for field, wrong in (("usage", False), ("item", 11), ("current", None)):
            with self.subTest(field=field), patch.object(self, field, wrong):
                self.call(*START, *self.token, code=3)
        st = read()
        st["settings"]["paused"] = True
        write(st)
        self.call(*START, *self.token, code=3)
        st["settings"]["paused"] = False
        write(st)
        QUEUE.write_text(self.ready.replace("farewell.txt", "colours.txt"))
        self.call(*START, *self.token, code=3)
        write({}, self.reservation)
        QUEUE.write_text(self.ready)
        self.call(*START, *self.token, code=3)
        self.assertEqual(self.count("worker-start"), 0)

    def test_pending_checks_resume(self):
        self.prepare_merge()
        self.call("set-pr", RUN, self.pr["url"], "status=waiting-checks")
        self.call("unlock", RUN, *self.token)
        self.lock()
        parked = json.loads(self.call("parked", RUN))
        self.assertIn(self.pr["url"], json.dumps(parked))
        self.assertEqual(self.count("run-use"), 1)
        self.assertEqual(self.count("worker-start"), 0)

    def test_start_refused(self):
        self.bound()
        self.refuse = "worker-start"
        self.call(*START, *self.token, code=3)
        self.assertTrue(QUEUE.is_file())
        self.assertIn("pending_start", read())
        self.call(*START, *self.token, code=3)
        self.assertEqual(self.count("worker-start"), 1)

    def test_uncertain_start(self):
        self.selected_start("high")
        self.refuse = "worker-show"
        self.call(*START, *self.token, code=3)
        st = read()
        self.assertEqual(st["pending_start"]["effort"], "high")
        st["settings"]["effort"] = "medium"
        write(st)
        self.call("unlock", RUN, *self.token)
        self.lock()
        self.call(*START, *self.token, code=3)
        self.refuse = None
        self.call("home-record", RUN, "--dispatch", "ctx_other", *self.token, code=3)
        record = ("home-record", RUN, "--dispatch", "ctx_home", *self.token)
        with patch.dict(self.effective, effort="medium"):
            self.assertIn("effort", self.call(*record, code=3))
        self.assertEqual(json.loads(self.call(*record))["effort"], "high")
        self.assertEqual(read()["workers"]["ctx_home"]["effort"], "high")
        self.assertEqual(self.count("worker-start"), 1)
        self.assertNotIn("pending_start", read())

    def test_interrupted_worker_save(self):
        self.selected_start("high")
        save = self.rs.save

        def interrupt(run, state):
            save(run, state)
            if "ctx_home" in state["workers"]:
                raise OSError("interrupted after registration")

        with patch.object(self.rs, "save", interrupt):
            self.call(*START, *self.token, code=3)
        self.assertEqual(read()["pending_start"]["effort"], "high")
        self.call("home-record", RUN, "--dispatch", "ctx_w2", *self.token, code=3)
        receipt = json.loads(self.call("home-record", RUN, "--dispatch", "ctx_home", *self.token))
        self.assertEqual(receipt["effort"], "high")
        self.assertEqual(read()["workers"]["ctx_home"]["effort"], "high")
        self.assertNotIn("pending_start", read())
        self.assertEqual(self.count("worker-start"), 1)

    def prepare_merge(self):
        self.bound()
        self.call("set-worker", RUN, "ctx_w2", "status=idle", "pr=" + self.pr["url"])
        return ("home-merge", RUN, "--url", self.pr["url"], "--head", self.pr["headRefOid"],
                "--subject", "Merge greeting", *self.token)

    def test_finished_fix_requires_deliberate_transition(self):
        merge = self.prepare_merge()
        url = self.pr["url"]
        self.call("set-pr", RUN, url, "status=fixing", "fix_rounds=1")
        self.call("record-worker", RUN, "--agent", "codex", "--dispatch", "ctx_fix", "--task", "task_fix",
                  "--branch", "Example/add-greeting", "--worktree", read()["workers"]["ctx_w2"]["worktree"],
                  "--parent", "ctx_w2", "--pr", url, "--item", "9", *self.token)
        self.call("set-worker", RUN, "ctx_fix", "status=idle", "pr=" + url)
        self.call(*merge, code=3)
        self.assertEqual(self.count("merge"), 0)
        self.call("set-pr", RUN, url, "status=waiting-checks")
        self.call(*merge)
        self.assertEqual(self.count("merge"), 1)

    def test_merge_guard(self):
        merge = self.prepare_merge()
        write([dict(name="build", state="SUCCESS", bucket="pass")], STUB / "pr-14.checks.json")
        for answer in ("owner: workflow", "coordinator: a pull request into main from Example/add-greeting, "
                       "run " + RUN + " at " + "a" * 40):
            def gated(args, **kw):
                if args[0].endswith("merge-check.sh"):
                    return 0, answer, ""
                return self.fake(args, **kw)
            with patch.object(self.rs, "tool", gated):
                self.assertIn("merge-check", self.call(*merge, code=3))
        st = read()
        st["lock"]["since"] = "2000-01-01T00:00:00Z"
        write(st)
        self.call(*merge, code=3)
        self.call("heartbeat", RUN, *self.token, code=3)
        self.assertEqual(self.count("merge"), 0)

    def test_wrong_head_target_or_checks(self):
        merge = self.prepare_merge()
        ok = dict(name="tests", state="SUCCESS", bucket="pass")
        for bad in ([], [dict(ok, state="SKIPPED", bucket="skipping")], [ok, dict(ok, state="NEUTRAL")],
                    [ok, dict(ok, state="PENDING")], [dict(ok, bucket="fail")]):
            write(bad, STUB / "pr-14.checks.json")
            self.call(*merge, code=3)
        write([ok], STUB / "pr-14.checks.json")
        for changes in (dict(baseRefName="prod"), dict(headRefName="wrong"), dict(isCrossRepository=True)):
            write(dict(self.pr, **changes), STUB / "pr-14.json")
            self.call(*merge, code=3)
        write(self.pr, STUB / "pr-14.json")
        self.moved = True
        self.call(*merge, code=3)
        self.assertEqual(self.count("merge"), 0)

    def test_draft_is_held(self):
        # decision 122: the worker opens its pull request as a draft while its own reviews run.
        merge = self.prepare_merge()
        write([dict(name="tests", state="SUCCESS", bucket="pass")], STUB / "pr-14.checks.json")
        for draft in (True, None, "false"):
            write(dict(self.pr, isDraft=draft), STUB / "pr-14.json")
            self.assertIn("draft", self.call(*merge, code=3))
        self.assertEqual(self.count("merge"), 0)
        write(dict(self.pr, isDraft=False), STUB / "pr-14.json")
        self.call(*merge)
        self.assertEqual(self.count("merge"), 1)

    def test_merge_and_cleanup(self):
        merge = self.prepare_merge()
        write([dict(name="tests", state="SUCCESS", bucket="pass"),
               dict(name="docs", state="SKIPPED", bucket="skipping")], STUB / "pr-14.checks.json")
        check = (HERE / "2026-12-06-cleanup-check.sh", RUN, "ctx_w2")
        self.assertEqual(command(*check).returncode, 3)
        self.assertEqual(json.loads(self.call(*merge))["skipped"], ["docs"])
        self.call(*merge, code=3)
        self.assertEqual(self.count("merge"), 1)
        self.call("set-pr", RUN, self.pr["url"], "status=merged")
        self.assertNotIn("release_pending", read())
        self.call("release-pr", RUN, code=3)
        ws = Path(read()["workers"]["ctx_w2"]["worktree"])
        write(dict(self.pr, state="MERGED", headRefName="other"), STUB / "pr-14.json")
        self.assertEqual(command(*check).returncode, 1)
        write(dict(self.pr, state="MERGED"), STUB / "pr-14.json")
        dirty = ws / "unsaved"
        dirty.touch()
        self.assertEqual(command(*check).returncode, 3)
        dirty.unlink()
        self.assertEqual(command(*check).returncode, 0)
        self.assertEqual(command("orca", "worktree", "rm", "--worktree", "path:" + str(ws),
                                 "--delete-branch", "--json").returncode, 0)
        self.assertFalse(ws.exists())

    def test_chat_worker(self):
        stuck = runpy.run_path(str(HERE / "2026-12-12-stuck-workers.py"))
        read = stuck["screen_of"]
        reply = {"transcript": {"messages": [{"role": "assistant", "blocks": [{"text": "working"}]}]}}
        with patch.dict(read.__globals__, orca_json=lambda args: reply if "auto" in args else None):
            self.assertEqual(read("ctx_chat", chat=True), ["working"])

    def test_stale(self):
        st = json.loads(FILE.read_text())
        st["lock"] = {"holder": "old", "since": "2000-01-01T00:00:00Z"}
        FILE.write_text(json.dumps(st))
        self.call(*LOCK, code=3)
        self.assertEqual(st, json.loads(FILE.read_text()))


if __name__ == "__main__":
    unittest.main(verbosity=2)
