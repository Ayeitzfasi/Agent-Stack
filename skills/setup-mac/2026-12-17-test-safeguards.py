"""Standalone safeguards. Use only throwaway repos, fabricated Orca records and real jscpd."""
import copy
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

KIT = Path(__file__).resolve().parents[2]
STARTER = KIT / "templates/project"
ADOPT = KIT / "skills/adopt-repo/2026-12-12-repo-setup-check.py"
RECOVER = KIT / "skills/restore-sessions/2026-12-17-recover-run.py"


class Sandbox(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.temp = Path(tmp.name).resolve()
        self.repo = self.temp / "checkout"
        self.repo.mkdir()
        self.env = dict(os.environ, ZEROE_AGENTIC_DIR=str(self.temp), GIT_CONFIG_NOSYSTEM="1",
                        GIT_CONFIG_GLOBAL=os.devnull, ORCA_CLI_COMMAND=str(self.temp / "orca"))
        for name in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE"):
            self.env.pop(name, None)
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture")

    def call(self, *args, **variables):
        return subprocess.run(args, cwd=self.repo, env=dict(self.env, **variables),
                              text=True, capture_output=True, timeout=90)

    def git(self, *args):
        result = self.call("git", *args)
        result.check_returncode()
        return result.stdout.strip()

    def commit(self):
        self.git("add", ".")
        self.git("commit", "-qm", "fixture")
        return self.git("rev-parse", "HEAD")


class Instructions(Sandbox):
    def test_actual_context(self):
        hook = KIT / "hooks/2026-12-06-core-rules.sh"
        initial = self.call("bash", hook)
        self.assertIn("/zeroe-start", initial.stdout)
        (self.temp / "zeroe-start-done").touch()
        text = json.loads(self.call("bash", hook).stdout)["hookSpecificOutput"]["additionalContext"]
        self.assertEqual(len(text.splitlines()), 10)
        shutil.copytree(STARTER, self.repo, dirs_exist_ok=True)
        paths = list((KIT / "bots").glob("*/SOUL.md"))
        self.assertGreaterEqual(len(paths), 5)
        for path in paths + [KIT / "bots/2026-12-06-worker-rules.md", KIT / "CLAUDE.md", self.repo / "CLAUDE.md"]:
            body = path.read_text()
            self.assertEqual(body.count(text), 1, path.name)
            self.assertIn("zeroe-start-done", body)
            self.assertIn("suggest /zeroe-start", body)
        for folder in (KIT, self.repo):
            pointer = (folder / "AGENTS.md").read_text()
            self.assertIn("[CLAUDE.md](CLAUDE.md)", pointer)
            self.assertIn("Core rules for every session", pointer)
            self.assertIn("## Core rules for every session", (folder / "CLAUDE.md").read_text())

    def gaps(self):
        return json.loads(self.call(sys.executable, "-I", ADOPT, "check", self.repo,
                                    "--format", "json").stdout)["instruction_gaps"]

    def test_legacy_template(self):
        old = self.temp / "old"
        old.mkdir()
        for name in ("CLAUDE.md", "AGENTS.md"):
            (old / name).write_text("# Working rules\n")
        local = self.repo / "CLAUDE.md"
        local.write_text("# Working rules\nLocal policy\n")
        result = self.call(sys.executable, "-I", ADOPT, "check", self.repo,
                           "--template", old, "--format", "json")
        self.assertEqual(result.returncode, 0)
        plan = json.loads(result.stdout)
        self.assertIn(["CLAUDE.md", "review outdated template"], plan["instruction_gaps"])
        self.assertFalse(any(w["path"] in ("CLAUDE.md", "AGENTS.md") for w in plan["writes"]))
        self.assertEqual(local.read_text(), "# Working rules\nLocal policy\n")

    def test_custom_adoption(self):
        rules, pointer = self.repo / "CLAUDE.md", self.repo / "AGENTS.md"
        rules.write_text("# Working rules\nLocal policy\n")
        pointer.write_text("Keep this too.\n")
        self.assertEqual(self.gaps(), [["AGENTS.md", "append starter pointer"], ["CLAUDE.md", "append core rules"]])
        self.assertEqual(rules.read_text(), "# Working rules\nLocal policy\n")
        self.assertEqual(pointer.read_text(), "Keep this too.\n")
        with rules.open("a") as out:
            source = (STARTER / rules.name).read_text()
            out.write(source[source.index("<!-- jscpd:ignore-start — Agents load"):])
        with pointer.open("a") as out:
            out.write((STARTER / pointer.name).read_text())
        self.assertEqual(self.gaps(), [])
        rules.write_text(rules.read_text().replace("Never guess.", "Guess."))
        self.assertEqual(self.gaps(), [["CLAUDE.md", "review changed rules"]])
        (self.repo / "AGENTS.override.md").symlink_to(pointer)
        self.assertIn(["AGENTS.override.md", "review active override"], self.gaps())


class Restart(Sandbox):
    def setUp(self):
        super().setUp()
        self.git("remote", "add", "origin", "https://github.com/example/demo.git")
        (self.repo / "sample").touch()
        self.commit()
        ws = self.temp / "space with spaces"
        self.git("worktree", "add", "-qb", "repair", str(ws))
        self.ws = str(ws)
        folder = self.temp / "coordinator/run_demo"
        (folder / "queue").mkdir(parents=True)
        (folder / "queue/next.md").touch()
        self.state = folder / "state.json"
        self.state.write_text(json.dumps(dict(version=1, repo="example/demo", repo_path=str(self.repo),
            run_id="run_demo", project_chat="chat1", settings={"paused": {"by": "fixture"}}, prs={},
            workers={"ctx_one": dict(task_id="task_a", worktree=str(ws), branch="repair", status="running")})))
        self.mail = folder / "pending"
        self.mail.write_text("unread")
        ident = dict(runId="run_demo", taskId="task_a", dispatchId="ctx_one")
        wsid = "repo::" + str(ws)
        self.orca = {
            "run-show": {"run": dict(id="run_demo", coordinator_handle=None, consumer_generation=2, legacy=False)},
            "run-current": {"runId": "run_demo"},
            "list": {"items": [dict(id=9, chatId="chat1", status="needs-you")]},
            "task-list": {"runId": "run_demo", "tasks": [
                dict(id="task_a", status="dispatched", dispatchId="ctx_one", assignee="orca_session_id:chat_worker"),
                dict(id="task_b", status="pending"), dict(id="task_c", status="completed")]},
            "worker-list": {"scope": {"run": "run_demo"}, "workers": [dict(
                **ident, dispatchStatus="dispatched", agentTerminalHandle=None,
                projection=dict(**ident, workspace={"id": wsid}, liveness=dict(
                    verdict="live", observedAt=int(time.time() * 1000))))]},
            "worker-show": {"dispatch": dict(id="ctx_one", runId="run_demo", taskId="task_a",
                assigneeHandle="orca_session_id:chat_worker", status="dispatched"),
                "worker": dict(dispatchId="ctx_one", worktreeId=wsid,
                               residualResources=[{"sessionId": "chat_worker"}])}}
        cli = self.temp / "orca"
        cli.write_text("""#!/usr/bin/env python3
import json, sys
from pathlib import Path
args = sys.argv[1:]
key = args[2] if args[:2] == ["bot", "item"] else args[1]
data = json.loads(Path(__file__).with_name("records").read_text())
assert key in data and "--environment" in args and "local" in args
if key == "list":
    assert "--all" in args
    if "--here" in args:
        key = "here" if "here" in data else "list"
    elif "--bot" in args and args[args.index("--bot")+1] == "orchestrator":
        assert args[args.index("--chat")+1] == "chat1"
    else:
        assert args[args.index("--chat")+1] == "home_now" and args[args.index("--bot")+1] == "demo-manager"
if key == "run-current" and "--from" in args:
    key = "from" if "from" in data else key
if key == "worker-show" and "botId" in data["list"]:
    key = args[args.index("--dispatch")+1]
if "--cursor" in args and "botId" in data["list"]:
    key = args[args.index("--cursor")+1]
if key in ("worker-list", "task-list"):
    assert args[args.index("--run")+1] == "run_demo"
print(json.dumps(dict(ok=True, result=data[key])))
""")
        cli.chmod(0o700)

    def recover(self, refuse=False, **fields):
        (self.temp / "records").write_text(json.dumps(self.orca))
        flags = dict(run="run_demo", repo="example/demo", chat="chat1", coordinator="orca_session_id:bound")
        flags.update(fields)
        args = [part for k, v in flags.items() for part in ("--" + k.replace("_", "-"), v)]
        before = self.state.read_bytes()
        result = self.call(sys.executable, "-I", RECOVER, *args)
        self.assertEqual(self.mail.read_text(), "unread")
        self.assertEqual(self.state.read_bytes(), before)
        self.assertEqual(result.returncode, 1 if refuse else 0, result.stderr)
        if refuse:
            self.assertEqual(result.stdout, "")
        else:
            return json.loads(result.stdout)

    def home(self):
        """Two pages each. The worker state outlives the previous chat route."""
        state = json.loads(self.state.read_text())
        now = int(time.time() * 1000)
        home = dict(botId="bot_sample", botName="demo-manager")
        items, workers = [], []
        for n, name in enumerate(("one", "two", "three", "deferred", "old"), 1):
            did = "ctx_" + name
            task = "task_a" if n == 1 else "task_" + name
            planned = n in (2, 3, 4)
            failed = n >= 4
            if n > 1:
                ws = self.temp / name
                self.git("worktree", "add", "-qb", name, str(ws))
                state["workers"][did] = dict(task_id=task, worktree=str(ws), branch=name,
                                              status="failed" if failed else "running")
            workspace = "repo::" + state["workers"][did]["worktree"]
            identity = dict(runId="run_demo", taskId=task, dispatchId=did)
            handle = "structworker:" + name
            phase = "failed" if failed else "dispatched"
            view = dict(**identity, workspace=dict(id=workspace, kind="folder_or_worktree"),
                        stage=dict(activity="done" if planned else "working"),
                        liveness=dict(verdict="exited" if failed else "live", observedAt=now))
            workers.append(dict(**identity, agentTerminalHandle=handle, dispatchStatus=phase,
                                workerState="stopped" if n == 5 else "failed" if failed else "ready",
                                projection=view, terminalState="released" if failed else "active"))
            tasks = self.orca["task-list"]["tasks"]
            if n == 1:
                tasks[0]["assignee"] = handle
            else:
                tasks.append(dict(id=task, status="completed" if n == 5 else phase,
                                  **({} if failed else dict(assignee=handle, dispatchId=did))))
            if not failed:
                self.orca[did] = dict(
                    dispatch=dict(id=did, runId="run_demo", taskId=task, assigneeHandle=handle, status=phase),
                    worker=dict(dispatchId=did, worktreeId=workspace,
                                residualResources=[dict(kind="terminal", sessionId="session_" + name)]))
            items.append(dict(number=n, uid="uid_" + name, chat=dict(id="home_now", kind="home"),
                              status="closed" if n == 5 else "planned" if planned else "in-progress",
                              links=[dict(kind="dispatch", ref="dispatch:" + did)]))
        items.append(dict(number=6, uid="uid_other", chat=dict(id="home_now", kind="home"),
                          status="planned", links=[dict(kind="url", ref="unrelated")]))
        self.state.write_text(json.dumps(state))
        self.orca["list"] = dict(**home, items=items[:2], nextCursor="more_items")
        self.orca["more_items"] = dict(**home, items=items[2:])
        for key, part, cursor in (("worker-list", workers[:1], "more_workers"), ("more_workers", workers[1:], None)):
            self.orca[key] = dict(scope=dict(run="run_demo"), workers=part,
                                  page=dict(hasMore=bool(cursor), nextCursor=cursor, total=len(workers)))
        return dict(chat="home_now", bot="demo-manager", bot_id="bot_sample")

    def test_bound_home_restart(self):
        flags = self.home()
        result = self.recover(**flags)
        self.assertEqual(result, self.recover(**flags))
        self.assertEqual(result["chat"], "home_now")
        self.assertEqual(result["items"]["4"]["uid"], "uid_deferred")
        self.assertEqual(set(result["workers"]), {"ctx_one"})
        self.assertEqual(result["workers"]["ctx_one"]["session"], "orca_session_id:session_one")
        self.assertEqual(set(result["paused_workers"]), {"ctx_two", "ctx_three"})
        self.assertEqual(result["paused_workers"]["ctx_two"]["item"], 2)
        self.assertEqual(result["paused_workers"]["ctx_three"]["activity"], "done")
        self.assertEqual(result["deferred"], {"ctx_deferred": dict(task="task_deferred", item=4,
                         workspace=str(self.temp / "deferred"), branch="deferred", status="failed")})
        self.assertEqual(result["tasks"], {"task_a": "dispatched", "task_b": "pending",
                                         "task_two": "dispatched", "task_three": "dispatched"})
        self.assertEqual(result["items"]["6"]["classification"], "unlinked")
        self.assertEqual(result["items"]["5"]["classification"], "settled")
        self.assertEqual(set(result["holds"]), {"paused", "planned-work", "deferred-attempt"})

    def test_home_identity(self):
        flags = self.home()
        for key in ("bot", "bot_id", "chat"):
            self.recover(True, **dict(flags, **{key: "other"}))
        self.orca["here"] = dict(self.orca["list"], botId="wrong")
        self.recover(True, **flags)
        del self.orca["here"]
        self.orca["more_items"]["items"][0]["chat"]["kind"] = "project"
        self.recover(True, **flags)

    def test_home_links(self):
        flags = self.home()
        item = self.orca["more_items"]["items"][1]
        item["links"][0]["ref"] = "dispatch:ctx_one"
        self.recover(True, **flags)
        item["links"][0]["ref"] = "dispatch:ctx_unknown"
        result = self.recover(**flags)
        self.assertEqual(result["deferred"], {})
        self.assertEqual(result["items"]["4"]["classification"], "unknown")
        self.assertIn("unknown-dispatch", result["holds"])

    def test_home_unknown_and_unlinked_workers(self):
        flags = self.home()
        self.orca["worker-list"]["workers"][0]["projection"]["liveness"]["verdict"] = "unverifiable"
        result = self.recover(**flags)
        self.assertEqual(set(result["uncertain"]), {"ctx_one"})
        self.assertFalse(result["workers"])
        self.orca["list"]["items"][0]["links"] = []
        result = self.recover(**flags)
        self.assertIn("unlinked-worker", result["holds"])
        self.assertFalse(result["workers"] or result["uncertain"])

    def test_home_page_errors(self):
        flags = self.home()
        for page in (dict(hasMore=True), dict(hasMore=False, nextCursor="unexpected"),
                     dict(hasMore=True, nextCursor="more_workers")):
            self.orca["more_workers"]["page"] = page
            self.recover(True, **flags)

    def test_home_failed_branch_and_stale_binding(self):
        flags = self.home()
        self.orca["from"] = {"runId": None}
        self.recover(True, **flags)
        del self.orca["from"]
        self.git("-C", str(self.temp / "deferred"), "branch", "-m", "changed")
        self.recover(True, **flags)

    def test_two_fresh_processes_no_register(self):
        first = self.recover()
        self.assertEqual(first, self.recover())
        self.assertEqual((first["run"], first["items"], first["queue"], first["holds"]),
                         ("run_demo", {"9": "needs-you"}, ["next.md"], ["paused"]))
        self.assertEqual(first["tasks"], {"task_a": "dispatched", "task_b": "pending"})
        self.assertEqual(first["workers"], {"ctx_one": dict(task="task_a", workspace=self.ws, branch="repair",
            status="running", session="orca_session_id:chat_worker", assignee="orca_session_id:chat_worker",
            liveness="live")})

    def test_mismatch(self):
        self.recover(True, chat="other")
        self.recover(True, repo="another/demo")
        self.orca["run-current"]["runId"] = "run_other"
        self.recover(True)

    def test_duplicates(self):
        for key, field in (("list", "items"), ("worker-list", "workers"), ("task-list", "tasks")):
            rows = self.orca[key][field]
            rows.append(copy.deepcopy(rows[0]))
            self.recover(True)
            rows.pop()

    def test_wrong_chat_item_and_cursor(self):
        self.orca["list"]["items"][0]["chatId"] = "other"
        self.recover(True)
        self.orca["list"] = {"items": [], "nextCursor": "repeated"}
        self.recover(True)

    def test_terminal_worker_and_wrong_workspace(self):
        row = self.orca["worker-list"]["workers"][0]
        row["agentTerminalHandle"] = "worker_handle"
        self.orca["task-list"]["tasks"][0]["assignee"] = "worker_handle"
        self.orca["worker-show"]["dispatch"]["assigneeHandle"] = "worker_handle"
        self.assertEqual(self.recover()["workers"]["ctx_one"]["assignee"], "worker_handle")
        row["projection"]["workspace"]["id"] = "repo::different"
        self.recover(True)

    def test_unknown_stale_and_closed(self):
        row = self.orca["worker-list"]["workers"][0]
        row["projection"]["liveness"] = {"verdict": "unknown"}
        self.assertIn("check-liveness", self.recover()["holds"])
        row["projection"]["liveness"] = {"verdict": "live", "observedAt": 1}
        self.assertIn("stale-observation", self.recover()["holds"])
        row["dispatchStatus"] = "completed"
        self.assertIn("unmatched-work", self.recover()["holds"])

    def test_wrong_branch_and_worker(self):
        self.orca["worker-show"]["worker"]["residualResources"][0]["sessionId"] = "other"
        self.recover(True)
        self.orca["worker-show"]["worker"]["residualResources"] = []
        self.git("-C", self.ws, "branch", "-m", "moved")
        self.recover(True)


class CopyScan(Sandbox):
    def setUp(self):
        super().setUp()
        self.steps = []
        for root, job in ((KIT, "static"), (STARTER, "checks")):
            workflow = next((root / ".github/workflows").glob("*checks*.yml"))
            data = json.loads(subprocess.check_output(["ruby", "-ryaml", "-rjson", "-e",
                "puts JSON.generate(YAML.safe_load(File.read(ARGV[0])))", str(workflow)]))
            steps = data["jobs"][job]["steps"]
            scan, = [s for s in steps if "jscpd@5.4.3" in s.get("run", "")]
            self.assertFalse(scan.get("if") or scan.get("continue-on-error"))
            self.assertIn("pull_request.base.sha", scan["env"]["PR_BASE"])
            self.assertIn("github.event.before", scan["env"]["PUSH_BEFORE"])
            self.assertEqual(steps[0]["with"]["fetch-depth"], 0)
            self.steps.append(scan["run"])
        self.assertEqual(*self.steps)
        self.original = self.repo / "source.ts"
        self.original.write_text("".join(f"const sample{i} = Math.max(20, {i}) + 100;\n" for i in range(24)))
        self.base = self.commit()
        (self.repo / "clean.ts").write_text("export const active = true;\n")
        self.clean = self.commit()

    def scan(self, script, event, base, head, code):
        result = self.call("bash", "-c", script, EVENT=event, SCAN_HEAD=head,
                           PR_BASE=base if event == "pull_request" else "", PUSH_BEFORE=base if event == "push" else "")
        if code is None:
            self.assertNotEqual(result.returncode, 0)
            self.assertNotIn("No new clones", result.stdout)
            return
        self.assertEqual(result.returncode, code, result.stderr[-200:])
        if code == 0:
            self.assertIn("No new clones", result.stdout)
        elif code == 1:
            self.assertIn("ERROR: jscpd found", result.stderr + result.stdout)

    def test_both_jobs_on_real_changes(self):
        for index, step in enumerate(self.steps):
            self.git("update-ref", "refs/remotes/origin/main", self.clean)
            for event in ("pull_request", "push"):
                self.scan(step, event, self.base, self.clean, 0)
            if index == 0:
                shutil.copy(STARTER / ".jscpd.json", self.repo)
        shutil.copy(self.original, self.repo / "copy.ts")
        duplicate = self.commit()
        self.git("update-ref", "refs/remotes/origin/main", duplicate)
        for step in self.steps:
            for event in ("pull_request", "push"):
                self.scan(step, event, self.clean, duplicate, 1)
        self.scan(self.steps[1], "push", "0" * 40, duplicate, 1)

    def test_bad_history(self):
        step = self.steps[0]
        self.scan(step, "push", "0" * 40, self.clean, 0)
        for base in ("", self.clean, "--help"):
            self.scan(step, "push", base, self.clean, 2)
        self.scan(step, "push", "f" * 40, self.clean, None)
        (self.repo / ".git/shallow").write_text(self.clean + "\n")
        self.scan(step, "pull_request", self.base, self.clean, 2)


if __name__ == "__main__":
    unittest.main(verbosity=2)
