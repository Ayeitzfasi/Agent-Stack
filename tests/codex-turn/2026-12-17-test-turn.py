"""Synthetic sanitized captures only. Run the actual stdin interface."""
from copy import deepcopy
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
CHECK = HERE / "2026-12-17-check-turn.py"
PLUGIN = "zeroe-agentic@zeroe"


def fixture():
    context = dict(account="a1", server="s1", threadId="t1", turnId="u1", cwd="/work1", root="/kit1")
    hooks = []
    events = []

    def boundary(method, status):
        turn = dict(id="u1", status=status, error=None)
        events.append(dict(method=method, params=dict(threadId="t1", turn=turn)))

    def host(n, source, event, managed):
        identity = dict(source=source, sourcePath="/host" + n, eventName=event,
                        displayOrder=int(n) - 1, handlerType="command")
        hooks.append(dict(identity, key="k" + n, pluginId=None, command="c" + n,
                          currentHash="h" + n, enabled=True, isManaged=managed,
                          trustStatus="managed" if managed else "trusted", matcher=None,
                          timeoutSec=600, additionalContextLimit=None, statusMessage=None,
                          environmentId=None, **{"async": False}))
        for method, status in (("hook/started", "running"), ("hook/completed", "completed")):
            run = dict(identity, id="r" + n, status=status, entries=[], executionMode="sync",
                       scope="turn", statusMessage=None, startedAt=int(n))
            events.append(dict(method=method, params=dict(threadId="t1", turnId="u1", run=run)))

    boundary("turn/started", "inProgress")
    host("1", "user", "userPromptSubmit", False)
    host("2", "mdm", "stop", True)
    boundary("turn/completed", "completed")
    plugin = dict(id=PLUGIN, name="zeroe-agentic", installed=True, enabled=True,
                  availability="AVAILABLE", disabledReason=None)
    plugins = dict(marketplaces=[dict(name="zeroe", plugins=[plugin])], marketplaceLoadErrors=[])
    skills = [dict(name="zeroe-agentic:" + d.name, path="/kit1/skills/" + d.name + "/SKILL.md",
                   enabled=True, pluginId=PLUGIN)
              for d in sorted((HERE.parents[1] / "skills").iterdir()) if (d / "SKILL.md").is_file()]
    assert len(skills) >= 26
    row = dict(cwd="/work1", errors=[], warnings=[], hooks=hooks)
    sample = dict(context=context, plugins=plugins, skills=dict(cwd="/work1", skills=skills, errors=[]),
                  fresh=dict(params=dict(cwds=["/work1"]), row=row),
                  loaded=dict(params=dict(threadId="t1"), row=row))
    stream = dict(context=context, count=len(events), complete=True, reviewErrors=[], events=events)
    # Round trip to give each observation independent objects.
    return json.loads(json.dumps(dict(context=context, baseline=hooks, expected=["k1", "k2"],
                                      before=sample, after=sample, stream=stream)))


passed = 0


def check(label, doc, valid=False):
    global passed
    raw = doc if isinstance(doc, bytes) else json.dumps(doc).encode()
    result = subprocess.run([sys.executable, "-I", "-B", str(CHECK)], input=raw,
                            env={}, capture_output=True, timeout=10)
    if valid:
        ok = result.returncode == 0 and not result.stderr and result.stdout == (
            b"Supplied evidence matches one completed turn with expected host runs and no Zeroe hooks.\n")
    else:
        ok = result.returncode == 1 and not result.stdout and result.stderr == (
            b"Turn unverified. Check capture coverage, inventories and event matches locally.\n")
    if not ok:
        raise SystemExit("WRONG | " + label)
    passed += 1


def change(path, value):
    doc = fixture()
    parent = doc
    for key in path.split(".")[:-1]:
        parent = parent[int(key) if isinstance(parent, list) else key]
    parent[path.split(".")[-1]] = value
    check(path, doc)


def tests():
    base = fixture()
    check("two expected host runs", base, True)
    doc = fixture()
    doc["after"]["loaded"]["row"]["hooks"].reverse()
    check("inventory order is immaterial", doc, True)
    for key in base:
        check("missing " + key, {k: v for k, v in base.items() if k != key})
    for key in base["stream"]:
        doc = deepcopy(base)
        del doc["stream"][key]
        check("missing stream " + key, doc)
    for bad in (b"private malformed", b"\xff", b"[" * 3000, b" " * 262145 + json.dumps(base).encode(),
                json.dumps(base).replace('"enabled": true', '"enabled": false, "enabled": true').encode()):
        check("invalid or oversized input", bad)
    for area in ("before", "stream", "after"):
        for key, wrong in zip(base["context"], ("a2", "s2", "t2", "u2", "/work2", "/kit2")):
            change(area + ".context." + key, wrong)
    for key, value in [
        ("expected", []), ("expected", ["k1", "k1"]), ("baseline", []),
        ("stream.complete", False), ("stream.complete", 1), ("stream.count", 5),
        ("stream.reviewErrors", ["private"]), ("before.plugins.marketplaceLoadErrors", [{}]),
        ("before.plugins.marketplaces.0.name", "other"),
        ("before.plugins.marketplaces.0.plugins.0.enabled", 1),
        ("after.plugins.marketplaces.0.plugins.0.installed", False),
        ("after.plugins.marketplaces.0.plugins.0.id", "other"),
        ("after.plugins.marketplaces.0.plugins.0.availability", "DISABLED_BY_ADMIN"),
        ("after.plugins.marketplaces.0.plugins.0.disabledReason", {}),
        ("before.plugins.marketplaces", base["before"]["plugins"]["marketplaces"] * 2),
        ("before.skills.skills.0.enabled", False), ("after.skills.skills.0.pluginId", None),
        ("before.skills.skills.0.path", "/kit2/skills/other/SKILL.md"),
        ("after.skills.skills.0.name", "zeroe-agentic:missing"),
        ("before.skills.errors", [{}]), ("after.skills.cwd", "/work2"),
        ("before.loaded.params.threadId", "t2"), ("after.fresh.params.cwds", ["/work2"]),
        ("before.fresh.row.errors", [{}]), ("after.loaded.row.warnings", ["private"]),
        ("after.loaded.row.cwd", "/work2"), ("before.loaded.row.hooks", []),
        ("after.fresh.row.hooks", base["baseline"][:1]),
        ("stream.events.0.method", "turn/completed"), ("stream.events.0.params.turn.id", "u2"),
        ("stream.events.5.params.turn.status", "failed"), ("stream.events.5.params.turn.status", "interrupted"),
        ("stream.events.5.params.turn.error", {}), ("stream.events.5.params.threadId", "t2"),
        ("stream.events.5.params.turn.id", "u2"), ("stream.events.5.method", "turn/started"),
        ("stream.events.1.params.threadId", "t2"), ("stream.events.2.params.turnId", "u2"),
        ("stream.events.3.params.turnId", None), ("stream.events.4.method", "error"),
    ]:
        change(key, value)
    for key, value in dict(command="c9", currentHash="h9", key="k9", enabled=False, isManaged=False,
                           source="system", sourcePath="/host9", pluginId=PLUGIN, displayOrder=True,
                           eventName="sessionEnd", trustStatus="modified", matcher="m1", timeoutSec=1,
                           handlerType="prompt", statusMessage="private", environmentId="e1").items():
        change("after.loaded.row.hooks.1." + key, value)
    for key, value in dict(status="failed", entries=[{"kind": "error"}], id="r1", scope="thread",
                           statusMessage="private", source="plugin", sourcePath="/host9", eventName="sessionEnd",
                           displayOrder=False, handlerType="agent", startedAt=9, executionMode="async",
                           pluginId=PLUGIN).items():
        change("stream.events.4.params.run." + key, value)
    change("stream.events.3.params.run.status", "completed")
    change("stream.events.2.params.run.status", "blocked")
    change("stream.events.2.params.run.entries", [{"kind": "warning"}])
    change("before.skills.skills", base["before"]["skills"]["skills"][:-1])
    doc = fixture()
    skills = doc["after"]["skills"]["skills"]
    skills[0] = skills[1]
    check("duplicate skill masks omission", doc)
    doc = fixture()
    doc["before"]["loaded"]["row"]["hooks"].append(dict(base["baseline"][0], pluginId=PLUGIN, source="plugin"))
    check("old thread still lists kit despite clean fresh view", doc)
    for case in ("unchanged drift", "ambiguous", "unknown", "kit", "disabled", "missing plugin field"):
        doc = fixture()
        rows = doc["baseline"]
        if case == "unchanged drift":
            rows = deepcopy(rows)
            rows[1]["command"] = "c9"
        else:
            if case == "ambiguous":
                rows.append(dict(rows[1], key="k3"))
            elif case == "missing plugin field":
                del rows[1]["pluginId"]
            elif case == "disabled":
                rows[1]["enabled"] = False
            else:
                rows[1].update(source="unknown" if case == "unknown" else "plugin",
                               pluginId=None if case == "unknown" else PLUGIN)
                for event in doc["stream"]["events"][3:5]:
                    event["params"]["run"]["source"] = rows[1]["source"]
        for sample in (doc["before"], doc["after"]):
            for view in ("fresh", "loaded"):
                sample[view]["row"]["hooks"] = rows
        check(case, doc)
    for case in ("silence", "partial", "reordered", "reused", "unrelated", "kit run", "missing stop",
                 "missing start", "missing end", "extra error", "repeated host", "duplicate success", "wrong turn"):
        doc = fixture()
        stream = doc["stream"]
        events = stream["events"]
        if case == "silence":
            del events[1:-1]
        elif case == "partial":
            del events[3]
        elif case == "reordered":
            events[3], events[4] = events[4], events[3]
        elif case == "reused":
            for e in events[3:5]:
                e["params"]["run"]["id"] = "r1"
        elif case == "unrelated":
            for e in events:
                e["params"]["threadId"] = "t2"
        elif case == "wrong turn":
            for e in events[1:-1]:
                e["params"]["turnId"] = "u2"
        elif case == "duplicate success":
            events[3:5] = deepcopy(events[1:3])
            for e in events[3:5]:
                e["params"]["run"]["id"] = "r3"
        elif case == "kit run":
            for e in events[3:5]:
                e["params"]["run"]["source"] = "plugin"
        elif case == "missing stop":
            del events[3:5]
            doc["expected"].pop()
        elif case == "missing start":
            events.pop(0)
        elif case == "missing end":
            events.pop()
        elif case == "extra error":
            events.insert(-1, dict(method="error", params={}))
        else:
            more = deepcopy(events[3:5])
            for e in more:
                e["params"]["run"]["id"] = "r3"
            events[-1:-1] = more
            doc["expected"].append("k2")
        stream["count"] = len(events)
        check(case, doc, case == "repeated host")


if __name__ == "__main__":
    tests()
    print("%d passed, 0 wrong" % passed)
