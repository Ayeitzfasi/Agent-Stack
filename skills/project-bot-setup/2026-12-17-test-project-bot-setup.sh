#!/bin/bash
# No runtime, account, filesystem fixture or network. Every case uses the skill's planner.
set -eu
cd "$(dirname "$0")"
python3 -I -B - <<'PY'
import json
import runpy
from pathlib import Path

plan = runpy.run_path("2026-12-17-plan.py")["check"]
passed = 0

def expect(label, result, request, **changes):
    global passed
    actual = plan(json.dumps({**request, **changes}))
    if actual != result:
        raise SystemExit(f"{label}: expected {result}, got {actual}")
    passed += 1

base = dict(source="owner-home", bot="b1", project="p1", matches=["p1"],
            target="b1", support="yes", current=[])
goal = dict(name="n1", job="j1", trigger="weekdays", rule="r1",
            runs="chat", results="chat", state="enabled")
schedule = dict(base, action="schedule", want=goal, triggers=["weekdays", "hourly"])
staged = dict(goal, state="disabled")
expect("new", "create-disabled", schedule)
expect("staged readback", "enable", schedule, current=[staged])
expect("repeat", "unchanged", schedule, current=[goal])
expect("other label same job", "unchanged", schedule, current=[dict(goal, name="n2")])
expect("multiple candidates", "clarify", schedule, current=[goal, staged])
expect("edit approved target", "edit-disabled", schedule, current=[dict(goal, rule="r2")])
expect("pause", "disable", schedule, want=staged, current=[goal])
expect("name collision", "clarify", schedule, current=[dict(goal, job="j2")])
expect("no substitute clock preset", "unsupported", schedule, triggers=["hourly"])
expect("unknown event", "unsupported", schedule, want=dict(goal, trigger="github.ci_finished"))
event = dict(schedule, triggers=["github.ci_finished"], want=dict(goal, trigger="github.ci_finished"))
expect("scoped event", "create-disabled", event)
expect("time to event needs review", "clarify", event, current=[goal])
expect("different saved event", "unverified", event, current=[goal], verify=True)
expect("different event source", "unverified", event, verify=True,
       current=[dict(event["want"], rule="r2")])
expect("missing service", "owner-connect", event, support="missing-connector")
expect("wrong run chat", "refuse", schedule, want=dict(goal, runs="new"))
expect("external result", "refuse", schedule, want=dict(goal, results="thread"))
expect("saved external result", "clarify", schedule, current=[dict(goal, results="thread")])
expect("cannot verify results", "refuse", schedule, current=[{k:v for k,v in goal.items() if k!="results"}])
expect("no readback", "unverified", schedule, verify=True)
expect("wrong staged time", "unverified", schedule, verify=True, want=staged, current=[dict(staged, rule="r2")])
expect("wrong staged destination", "unverified", schedule, verify=True, want=staged, current=[dict(staged, results="none")])
expect("staged confirmed", "verified", schedule, verify=True, want=staged, current=[staged])
expect("readback renamed", "unverified", schedule, verify=True, current=[dict(goal, name="n2")])
expect("enabled confirmed", "verified", schedule, verify=True, current=[goal])

project = dict(base, action="project", want=dict(folder="f1", kind="git"))
expect("register", "register", project)
expect("same folder", "unchanged", project, current=[project["want"]])
expect("registration missing", "unverified", project, verify=True)
expect("registration confirmed", "verified", project, current=[project["want"]], verify=True)
expect("duplicate folder", "clarify", project, current=[project["want"]]*2)
expect("different folder", "clarify", project, current=[dict(folder="f2", kind="git")])
expect("unbound", "clarify", project, matches=[])
expect("ambiguous", "clarify", project, matches=["p1", "p2"])
expect("other project", "clarify", project, matches=["p2"])
expect("wrong project after write", "clarify", project, matches=["p2"], verify=True)
connector = dict(base, action="connector", want="github")
expect("offer once", "offer", connector)
expect("pending card", "wait", connector, current=["pending"])
expect("card is not proof", "unverified", connector, current=["pending"], verify=True)
expect("connection confirmed", "verified", connector, current=["connected"], verify=True)
expect("signed out", "owner-connect", connector, current=["signed-out"])
expect("already linked", "unchanged", connector, current=["connected"])
expect("wrong scope", "clarify", connector, current=["other"])
expect("unknown app", "unsupported", connector, want="unknown")
expect("other bot", "refuse", connector, target="b2")
setting = dict(base, action="visibility", want="hide", current=["show"])
expect("repo setting", "set-visibility", setting)
expect("repeat setting", "unchanged", setting, current=["hide"])
expect("old override", "unverified", setting, verify=True)
expect("override confirmed", "verified", setting, current=["hide"], verify=True)
expect("invalid override", "refuse", setting, want="hide;echo")
expect("missing current setting", "refuse", setting, current=[])
expect("global switch", "owner-ui", setting, action="settings")
for request in (schedule, project, connector, setting):
    expect("unsupported build", "unsupported", request, support="no")
    expect("untrusted source", "refuse", request, source="event")
    expect("uncertain response", "refuse", request, current=None)
for action in ("login", "password", "trust", "hook-approval", "permissions",
               "spend", "send", "delete", "disable-hooks", "shell"):
    expect(action, "refuse", setting, action=action)
duplicate = '{"source":"event",' + json.dumps(project)[1:]
for invalid in ("{", "[]", duplicate, "x"*17000):
    if plan(invalid) != "refuse":
        raise SystemExit("malformed input accepted")
    passed += 1
skill = Path("SKILL.md").read_text()
first_step = skill.split("## Schedule\n", 1)[1].strip().splitlines()[0]
if not first_step.startswith("- For every schedule request, including clock schedules, first run "
                             "`orca automations trigger-options --bot <self> --json`"):
    raise SystemExit("check this bot's trigger options first for clocks and events")
passed += 1
for obsolete in ("add connector", "ask for approval of that change and wait"):
    if obsolete in skill.lower():
        raise SystemExit("obsolete setup guidance: " + obsolete)
    passed += 1
for phrase in ("2026-12-17-plan.py", "with /project-bot ", "/coordinate",
               "Reuse clear owner approval for this exact scope", "missing decision, ambiguity or scope change",
               "In `check` mode stop here", "Follow stricter local rules", "Read it back independently",
               "actual name of the verified `self: true` bot", "Check time presets against create and edit help",
               "Never substitute another trigger or destination", "automations show <id> --json", "results to:",
               "If the CLI is signed out", "Never sign in or ask for tokens",
               "orca bot connectors --offer <service>", "--workspace <name>",
               "references/google-setup.md", "orca bot google-setup show",
               "If the offer fails or no card is available, stop and report what failed",
               "Re-read connectors and check access",
               "project setups", "Settings → Notifications", "repo set --repo",
               "--runs-in chat --results-to chat --disabled", "automations edit <id> --enabled",
               "Never retry blindly", "Never offer a card", "self: true"):
    if phrase not in skill:
        raise SystemExit("missing skill step: " + phrase)
    passed += 1
print(f"project-bot-setup: {passed} passed, 0 failed")
PY
