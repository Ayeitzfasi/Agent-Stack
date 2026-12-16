"""Fake local GitHub and Orca. Never contact a run, even on a failed assertion."""
import contextlib
import importlib.util
import io
import json
import os
import shutil
import runpy
from unittest.mock import patch
import subprocess
import sys
import unittest
from pathlib import Path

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
START = ("home-start", RUN, "--item", "9", "--queue-file", str(QUEUE), "--branch", BRANCH, "--worktree", str(WS))


def read(file=FILE):
    return json.loads(file.read_text())


def write(data, path=FILE):
    path.write_text(json.dumps(data))


class Home(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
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
                       "--no-parent", "--setup", "skip", "--json").returncode == 0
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
            return (0 if self.usage else 4), json.dumps(dict(action="start-codex", account="fixture")), ""
        if args[0] != os.environ["ORCA_CLI_COMMAND"]:
            if self.moved and args[1:3] == ["pr", "checks"]:
                write(dict(self.pr, headRefOid="b" * 40), STUB / "pr-14.json")
            return self.real(args, **kw)
        op = args[2]
        if op == self.refuse:
            return 1, '{"ok":false,"error":{"code":"consumer_fenced"}}', ""
        if op == "run-use":
            self.assertEqual(args[3:], ["--id", RUN, "--json"])
            self.current, self.generation = RUN, 8
        if op == "worker-start":
            self.assertIn("--spec-file", args)
            self.assertEqual(args[args.index("--worktree") + 1], "path:" + str(WS))
            self.assertEqual(args[args.index("--item") + 1], "9")
            self.assertIn("Session 42: Add the farewell file", args)
        result = {
            "chats": dict(bot="demo", chats=[dict(id="home", home=True, closed=False, self=self.self_chat)]),
            "item": dict(botId="demo", items=[dict(owner=dict(botId="demo"), chat=dict(id="home"),
                                                  status="planned", number=self.item)]),
            "run-current": dict(runId=self.current),
            "run-show": dict(run=dict(id=RUN, consumer_generation=self.generation,
                                      coordinator_handle=self.handle, legacy=0)),
            "run-use": {}, "worker-list": dict(workers=[]),
            "worker-start": dict(dispatchId="ctx_home", taskId="task_home"),
            "worker-show": dict(worker=dict(dispatchId="ctx_home", worktreeId="demo::" + str(WS),
                                            startOptions=dict(agent="codex")),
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

    def test_start(self):
        self.bound()
        self.call(*START, *self.token)
        worker = read()["workers"]["ctx_home"]
        self.assertEqual((worker["item"], worker["task_id"], worker["files"]), (9, "task_home", ["farewell.txt"]))
        self.call(*START, *self.token, code=3)
        self.assertEqual(self.count("worker-start"), 1)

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
        self.bound()
        self.refuse = "worker-show"
        self.call(*START, *self.token, code=3)
        self.call("unlock", RUN, *self.token)
        self.lock()
        self.call(*START, *self.token, code=3)
        self.refuse = None
        self.call("home-record", RUN, "--dispatch", "ctx_other", *self.token, code=3)
        self.call("home-record", RUN, "--dispatch", "ctx_home", *self.token)
        self.assertEqual(self.count("worker-start"), 1)
        self.assertNotIn("pending_start", read())

    def prepare_merge(self):
        self.bound()
        self.call("set-worker", RUN, "ctx_w2", "status=idle", "pr=" + self.pr["url"])
        return ("home-merge", RUN, "--url", self.pr["url"], "--head", self.pr["headRefOid"],
                "--subject", "Merge greeting", *self.token)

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
