"""Compare redacted observations from Home. Never call Orca or emit input."""
import json
import re
import sys


def require(condition):
    if not condition:
        raise ValueError


def unique(pairs):
    row = dict(pairs)
    require(len(row) == len(pairs))
    return row


def alias(value, prefix):
    require(isinstance(value, str) and re.fullmatch(prefix + "[1-9][0-9]{0,5}", value))


def schedule(want, current, triggers, verify):
    require(isinstance(triggers, list) and len(triggers) <= 256)
    for row in [want] + current:
        require(isinstance(row, dict) and row.keys() == {
            "name", "job", "trigger", "rule", "runs", "results", "state"})
        alias(row["name"], "n")
        alias(row["job"], "j")
        alias(row["rule"], "r")
        require(row["state"] in ("enabled", "disabled"))
        require(row["runs"] in ("chat", "new"))
        require(row["results"] in ("chat", "thread", "none", "external"))
    for trigger in triggers + [row["trigger"] for row in [want] + current]:
        require(isinstance(trigger, str) and re.fullmatch("[a-z][a-z0-9_.]{0,63}", trigger))
    require(want["runs"] == want["results"] == "chat")
    if want["trigger"] not in triggers:
        return "unsupported"
    if verify:
        return "verified" if current == [want] else "unverified"
    if not current:
        return "create-disabled"
    saved = current[0]
    if (saved["job"] != want["job"] or saved["runs"] != "chat"
            or saved["results"] != "chat"
            or ("." in saved["trigger"]) != ("." in want["trigger"])):
        return "clarify"
    # A rename cannot make a second copy safe. Keep the actual name on edits.
    if any(saved[k] != want[k] for k in ("trigger", "rule")):
        return "edit-disabled"
    if saved["state"] == want["state"]:
        return "unchanged"
    return "enable" if want["state"] == "enabled" else "disable"


def decide(source, bot, target, project, matches, action, support, want, current,
           verify=False, triggers=None):
    require(source == "owner-home" and type(verify) is bool)
    alias(bot, "b")
    require(target == bot)
    alias(project, "p")
    if matches != [project]:
        return "clarify"
    require(isinstance(current, list))
    if len(current) > 1:
        return "clarify"
    if action == "settings":
        return "owner-ui"
    require(action in ("schedule", "connector", "project", "visibility"))
    if support == "no":
        return "unsupported"
    if action == "schedule" and support == "missing-connector":
        return "owner-connect"
    require(support == "yes")
    if action == "schedule":
        return schedule(want, current, triggers, verify)
    require(triggers is None)
    if action == "project":
        for row in [want] + current:
            require(isinstance(row, dict) and row.keys() == {"folder", "kind"})
            alias(row["folder"], "f")
            require(row["kind"] in ("git", "folder"))
        change = "clarify" if current else "register"
    elif action == "connector":
        if want not in ("github", "linear", "slack", "google"):
            return "unsupported"
        want = "connected"
        change = "offer"
        if current:
            change = {"connected": "unchanged", "pending": "wait",
                      "signed-out": "owner-connect", "other": "clarify"}[current[0]]
    else:
        require(current and all(v in ("inherit", "show", "hide") for v in [want] + current))
        change = "set-visibility"
    if verify:
        return "verified" if current == [want] else "unverified"
    return "unchanged" if current == [want] else change


def check(raw):
    try:
        require(len(raw) <= 16384)
        return decide(**json.loads(raw, object_pairs_hook=unique))
    except (ValueError, KeyError, TypeError, RecursionError):
        return "refuse"


if __name__ == "__main__":
    print(check(sys.stdin.buffer.read(16385)))
