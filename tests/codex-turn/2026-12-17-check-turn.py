"""Check a sanitized projection of one Codex 0.178.0 turn, offline."""
from collections import Counter
import json
from pathlib import Path
import runpy
import sys

SKILLS = Path(__file__).resolve().parents[2] / "skills"
# Reuse the offline projection guards and the updater's source of plugin identity.
guards = runpy.run_path(str(SKILLS / "project-bot-setup/2026-12-17-plan.py"))
require, alias = guards["require"], guards["alias"]
PLUGIN = runpy.run_path(str(SKILLS / "setup-mac/2026-12-13-setup-mac.py"))["CODEX_PLUGIN"]
NAME, MARKET = PLUGIN.split("@")
LIMIT = 256 * 1024
SOURCES = {"system", "user", "project", "mdm", "sessionFlags", "cloudRequirements",
           "cloudManagedConfig", "legacyManagedConfigFile", "legacyManagedConfigMdm"}
EVENTS = {"preModelRequest", "postModelRequest", "preToolUse", "permissionRequest",
          "postToolUse", "preCompact", "postCompact", "sessionStart", "sessionEnd",
          "userPromptSubmit", "subagentStart", "subagentStop", "stop", "interrupt"}
IDENTITY = "source sourcePath eventName handlerType displayOrder"


def fields(row, names):
    require(isinstance(row, dict) and row.keys() == set(names.split()))


def number(value):
    require(type(value) is int and 0 <= value < 2**63)


def identity(row):
    # Runs lack pluginId, key and command. Never guess between two matches.
    number(row["displayOrder"])
    alias(row["sourcePath"], "/host")
    require(row["eventName"] in EVENTS and row["source"] in SOURCES and row["handlerType"] == "command")
    return tuple(row[k] for k in IDENTITY.split())


def hosts(rows):
    require(isinstance(rows, list) and rows)
    by_id = {}
    keys = set()
    for h in rows:
        fields(h, IDENTITY + " key pluginId command currentHash enabled isManaged trustStatus "
               "async matcher timeoutSec environmentId additionalContextLimit statusMessage")
        for k, prefix in (("key", "k"), ("command", "c"), ("currentHash", "h"),
                          ("environmentId", "e"), ("matcher", "m")):
            if k in ("environmentId", "matcher") and h[k] is None:
                continue
            alias(h[k], prefix)
        require(h["pluginId"] is None and h["statusMessage"] is None and h["async"] is False)
        number(h["timeoutSec"])
        if h["additionalContextLimit"] is not None:
            number(h["additionalContextLimit"])
        require(type(h["isManaged"]) is bool and type(h["enabled"]) is bool)
        require(h["trustStatus"] == ("managed" if h["isManaged"] else "trusted"))
        key = identity(h)
        require(key not in by_id and h["key"] not in keys)
        by_id[key] = h
        keys.add(h["key"])
    return by_id


def snapshot(sample, context, baseline, skills):
    fields(sample, "context plugins skills fresh loaded")
    require(sample["context"] == context)
    # plugin/list uses PluginSummary.id. The separate CLI uses pluginId.
    plugins = sample["plugins"]
    require(plugins == {"marketplaceLoadErrors": [], "marketplaces": [{
        "name": MARKET, "plugins": [{"id": PLUGIN, "name": NAME, "enabled": True, "installed": True,
                                      "availability": "AVAILABLE", "disabledReason": None}]
    }]})
    plugin = plugins["marketplaces"][0]["plugins"][0]
    require(plugin["installed"] is True and plugin["enabled"] is True)
    catalog = sample["skills"]
    fields(catalog, "cwd skills errors")
    require(catalog["errors"] == [] and catalog["cwd"] == context["cwd"])
    require(isinstance(catalog["skills"], list) and len(catalog["skills"]) == len(skills))
    seen = set()
    for row in catalog["skills"]:
        fields(row, "pluginId name enabled path")
        name = row["name"]
        require(name in skills and name not in seen and row["path"] == skills[name])
        require(row["enabled"] is True and row["pluginId"] == PLUGIN)
        seen.add(name)
    for view, params in (("fresh", {"cwds": [context["cwd"]]}), ("loaded", {"threadId": context["threadId"]})):
        fields(sample[view], "params row")
        require(sample[view]["params"] == params)
        row = sample[view]["row"]
        fields(row, "cwd hooks errors warnings")
        require(row["cwd"] == context["cwd"] and row["errors"] == row["warnings"] == [])
        require(hosts(row["hooks"]) == baseline)


def boundary(event, method, status, context):
    fields(event, "method params")
    p = event["params"]
    fields(p, "threadId turn")
    require(event["method"] == method and p["threadId"] == context["threadId"])
    require(p["turn"] == {"id": context["turnId"], "status": status, "error": None})


def stream(data, context, baseline, expected):
    fields(data, "context complete reviewErrors count events")
    require(data["context"] == context and data["complete"] is True and data["reviewErrors"] == [])
    events = data["events"]
    number(data["count"])
    require(isinstance(events, list) and len(events) == data["count"] == 2 + 2 * len(expected))
    boundary(events[0], "turn/started", "inProgress", context)
    boundary(events[-1], "turn/completed", "completed", context)
    pending, seen, completed = {}, set(), Counter()
    for event in events[1:-1]:
        fields(event, "method params")
        p = event["params"]
        fields(p, "threadId turnId run")
        require(p["threadId"] == context["threadId"] and p["turnId"] == context["turnId"])
        run = p["run"]
        fields(run, IDENTITY + " id scope status entries statusMessage executionMode startedAt")
        require(run["scope"] == "turn" and run["executionMode"] == "sync")
        require(run["entries"] == [] and run["statusMessage"] is None)
        number(run["startedAt"])
        rid = run["id"]
        alias(rid, "r")
        key = identity(run)
        h = baseline[key]
        require(h["enabled"] and h["eventName"] not in ("sessionStart", "sessionEnd"))
        pair = key, run["startedAt"]
        if event["method"] == "hook/started":
            require(run["status"] == "running" and rid not in seen)
            seen.add(rid)
            pending[rid] = pair
        else:
            require(event["method"] == "hook/completed" and run["status"] == "completed")
            require(pending.pop(rid) == pair)
            completed[h["key"]] += 1
    require(not pending and completed == Counter(expected))


def verify(raw):
    require(len(raw) <= LIMIT)
    doc = json.loads(raw.decode("utf-8"), object_pairs_hook=guards["unique"])
    fields(doc, "context baseline expected before stream after")
    context = doc["context"]
    fields(context, "account server cwd root threadId turnId")
    for key, prefix in (("account", "a"), ("server", "s"), ("cwd", "/work"), ("root", "/kit"),
                        ("threadId", "t"), ("turnId", "u")):
        alias(context[key], prefix)
    baseline = hosts(doc["baseline"])
    expected = doc["expected"]
    require(isinstance(expected, list) and expected)
    for key in expected:
        alias(key, "k")
    for h in baseline.values():
        if h["enabled"] and h["matcher"] is None and h["eventName"] in ("stop", "userPromptSubmit"):
            require(h["key"] in expected)
    skills = {NAME + ":" + f.parent.name: context["root"] + "/" + f.relative_to(SKILLS.parent).as_posix()
              for f in SKILLS.glob("*/SKILL.md")}
    require(skills)
    snapshot(doc["before"], context, baseline, skills)
    snapshot(doc["after"], context, baseline, skills)
    stream(doc["stream"], context, baseline, expected)


if __name__ == "__main__":
    try:
        verify(sys.stdin.buffer.read(LIMIT + 1))
    except (ValueError, KeyError, TypeError, RecursionError, OSError):
        sys.exit("Turn unverified. Check capture coverage, inventories and event matches locally.")
    print("Supplied evidence matches one completed turn with expected host runs and no Zeroe hooks.")
