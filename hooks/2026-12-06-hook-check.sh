#!/bin/bash
# Hook check for /setup-mac (plan task "Make hooks safe for unattended runs", decision 29).
#
# Lists every Claude Code hook on this Mac by event, matcher and where it comes from, times
# the PreToolUse hooks that guard Bash, and flags anything that may send data out.
#
#   hooks/2026-12-06-hook-check.sh [--project <folder>] [--run-project-hooks]
#
# What it reads, and never changes:
#   - ~/.claude/settings.json (or $CLAUDE_CONFIG_DIR/settings.json);
#   - the project's .claude/settings.json and .claude/settings.local.json. The project is
#     --project, else the git repo around the current folder, else the current folder;
#   - macOS's managed settings, if IT put any there. They win over user and project settings,
#     as they do in Claude Code, so a plugin they turn on or off shows that way. Only the test
#     reads a stand-in file instead, and only when it sets both ZEROE_HOOK_CHECK_TEST=1 and
#     ZEROE_HOOK_CHECK_MANAGED; one of them alone changes nothing;
#   - every installed plugin's hooks: hooks/hooks.json and any hooks named in its plugin.json.
#     Plugins come from ~/.claude/plugins/installed_plugins.json. A plugin that is not on in
#     enabledPlugins is listed as off.
#
# What it runs: only some Bash guards, and only these. A Bash guard is a PreToolUse command
# hook whose matcher names Bash (such as "Bash" or "Bash|PowerShell"), from a source that is
# on. Each one it runs gets the harmless command `ls` three times, in an empty temporary
# folder. It shows the middle time and flags any over 300 ms. Without --run-project-hooks,
# each guard it runs gets that empty folder as CLAUDE_PROJECT_DIR, not the project. It never runs:
#   - a project guard, unless --run-project-hooks is given. A repo's own settings are only as
#     safe as the repo: Claude Code asks before it trusts a folder, and running them here
#     would skip that question. A project guard is one that:
#       - comes from the project's own .claude/settings.json or settings.local.json;
#       - comes from a plugin that is on only because the project's settings switch it on.
#         Without the flag, the project's enabledPlugins never switch a plugin on for this
#         check; the table still shows what they say ("on, by project settings");
#       - comes from user settings or a plugin, but its command or args name the project
#         folder or a file in it, for example through $CLAUDE_PROJECT_DIR.
#     They are listed with TIME "not run: project" and nothing more;
#   - a guard flagged NETWORK, or any guard in a plugin flagged NETWORK as a whole, even with
#     --run-project-hooks. It shows "not run: network";
#   - any hook that is not a Bash guard: a hook can write files or send data. That includes
#     PreToolUse hooks on every tool (matcher *, .* or none), such as Orca's status hook,
#     which report to other apps.
# A guard it runs may still write its own log, as it would in a session.
#
# What it looks at to flag NETWORK: each hook's command, its args, the files they name, and
# files beside those with the same name; for a plugin, every file in its hooks folder and its
# .mcp.json. A helper script reached some other way, for example a path built at run time or
# a program found on PATH, is not seen. So a guard with no flag can still send data out.
#
# What it prints leaves secrets out: a URL is shown as its scheme and host only, with no
# user:password@, path or query string. The values of -u/--user, -H/--header and --proxy-user
# are shown as ***, also when attached (-uadmin:pw shows as -u***), and so is anything that
# looks like a token or key.
#
# Flags:
#   SLOW         the middle of three runs took over 300 ms;
#   NETWORK      the hook's command, its args, or a file they name (see above) names a network
#                tool (curl, wget, nc, ssh, gh, ...) or a URL. A person checks whether it sends
#                data out, and agrees before it stays on;
#   PLUGIN OFF   the plugin is installed but not on, so its hooks do not run;
#   ON BY PROJECT SETTINGS  the plugin is on only because the project's settings say so;
#   NAMES THE PROJECT       a user or plugin hook names the project folder or a file in it;
#   ASKS/DENIES  the guard asked or refused on the harmless `ls`.
# TIME shows the middle time, or why the hook was not run: "not run: project",
# "not run: network", "not run: every tool", or "-" for any other hook.
# A plugin is flagged NETWORK as a whole when any file in its hooks folder or its .mcp.json
# names a network tool or a URL.
#
# Exits 0 after printing the table, 2 on a usage error. Works with macOS's bash 3.2 and python3.

set -u
project=""
run_project=0
usage="usage: $0 [--project <folder>] [--run-project-hooks]"
while [ $# -gt 0 ]; do
  case "$1" in
    --project)
      [ $# -ge 2 ] || { echo "$usage" >&2; exit 2; }
      project="$2"; shift ;;
    --run-project-hooks) run_project=1 ;;
    -h|--help) echo "$usage"; exit 0 ;;
    *) echo "$usage" >&2; exit 2 ;;
  esac
  shift
done
if [ -z "$project" ]; then
  project="$(git rev-parse --show-toplevel 2>/dev/null)" || project=""
  [ -n "$project" ] || project="$(pwd -P)"
fi
[ -d "$project" ] || { echo "not a folder: $project" >&2; exit 2; }

exec python3 -I - "$project" "$run_project" <<'PY'
import json, os, re, shlex, shutil, statistics, subprocess, sys, tempfile, time

project = os.path.realpath(sys.argv[1])
run_project = sys.argv[2] == "1"
# Where macOS keeps Claude Code's managed settings. The test points this at a made-up file,
# but only when both test-only variables are set, so a normal run always reads the real one.
MANAGED = "/Library/Application Support/ClaudeCode/managed-settings.json"
if os.environ.get("ZEROE_HOOK_CHECK_TEST") == "1" and os.environ.get("ZEROE_HOOK_CHECK_MANAGED"):
    MANAGED = os.environ["ZEROE_HOOK_CHECK_MANAGED"]
home = os.path.expanduser("~")
config = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(home, ".claude")
# The settings files, in the order Claude Code applies enabledPlugins: a later file wins over
# an earlier one, so managed settings win over all. The third field marks the project's own.
SETTINGS = [
    ("user settings", os.path.join(config, "settings.json"), False),
    ("project settings", os.path.join(project, ".claude", "settings.json"), True),
    ("project local settings", os.path.join(project, ".claude", "settings.local.json"), True),
    ("managed", MANAGED, False),
]
PROJECT_SOURCES = {label for label, _, own in SETTINGS if own}
SLOW_MS = 300
RUNS = 3
SAMPLE = "ls"

NET = re.compile(
    r"\b(curl|wget|ncat|netcat|nc|telnet|ssh|scp|sftp|rsync|ftp|gh|XMLHttpRequest|WebSocket|axios|urllib|"
    r"requests\.(?:get|post|put|request)|socket\.socket|https?\.request|net\.connect|fetch(?=\s*\())\b"
    r"|https?://[^\s\"'`)>]+|/dev/tcp/"
)
CODE_EXT = {"", ".sh", ".bash", ".zsh", ".js", ".mjs", ".cjs", ".ts", ".py", ".rb", ".pl", ".json"}


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return None


def read_text(path, limit=1_000_000):
    try:
        with open(path, "rb") as f:
            data = f.read(limit)
        if b"\0" in data[:4096]:
            return ""
        return data.decode("utf-8", "replace")
    except Exception:
        return ""


# Secrets that may sit in a hook's command or a URL. Matches are shown as ***.
# A URL is printed as its scheme and host only: no user:password@, path or query string.
URL = re.compile(r"\b([a-zA-Z][a-zA-Z0-9+.-]*://)(?:[^\s/@\"'`]*@)?([^\s/?#\"'`]*)([^\s?#\"'`]*)(?:[?#][^\s\"'`]*)?")
SECRET_NAME = r"[A-Za-z0-9_-]*(?:token|secret|passw(?:or)?d|pwd|api[_-]?key|access[_-]?key|auth|credential)[A-Za-z0-9_-]*"
SECRET_ASSIGN = re.compile(r"(?i)\b(" + SECRET_NAME + r")(\s*[=:]\s*)(['\"]?)[^\s'\"&;|]+")
SECRET_FLAG = re.compile(r"(?i)(--?" + SECRET_NAME + r")(\s+)(['\"]?)[^\s'\"&;|-][^\s'\"&;|]*")
SECRET_SHAPED = re.compile(
    r"\b(?:gh[pousr]_[A-Za-z0-9]{16,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{16,}|xox[abprs]-[A-Za-z0-9-]{10,}"
    r"|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30,}|eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_.-]{10,})"
    r"|(?i:bearer)\s+[A-Za-z0-9._~+/=-]{8,}")
# The values of these options, as curl and others take them, are always masked. The list is
# written once, here; SECRET_OPT and redact_args are built from it. A long option takes its
# value after = or a space. A short one also takes it attached, as in -uadmin:pw or -HAuth:x.
MASKED_OPTS = ("-u", "--user", "-H", "--header", "--proxy-user")
MASKED_SHORT = tuple(o for o in MASKED_OPTS if not o.startswith("--"))
MASKED_LONG = tuple(o for o in MASKED_OPTS if o.startswith("--"))
SECRET_OPT = re.compile(
    r"(?<!\S)((?:" + "|".join(map(re.escape, MASKED_LONG)) + r")(?:=|\s+)"
    r"|(?:" + "|".join(map(re.escape, MASKED_SHORT)) + r")(?:=|\s+)?)"
    r"""('[^']*'|"[^"]*"|[^\s'"]+)""")
LONG_TOKEN = re.compile(r"(?<![A-Za-z0-9_+=-])(?=[A-Za-z0-9_+=-]*[0-9])(?=[A-Za-z0-9_+=-]*[A-Za-z])[A-Za-z0-9_+=-]{32,}(?![A-Za-z0-9_+=-])")


def redact(text):
    """Cuts URLs down to scheme and host and masks anything token-shaped."""
    s = URL.sub(lambda m: m.group(1) + m.group(2), str(text or ""))
    s = SECRET_OPT.sub(lambda m: m.group(1) + "***", s)
    s = SECRET_SHAPED.sub("***", s)
    for pattern in (SECRET_ASSIGN, SECRET_FLAG):
        s = pattern.sub(lambda m: m.group(1) + m.group(2) + m.group(3) + "***", s)
    return LONG_TOKEN.sub("***", s)


def redact_args(args):
    """Like redact, for a hook's args. The arg after a MASKED_OPTS option is masked whole, and
    so is the rest of an arg that starts with a short one (-uadmin:pw shows as -u***)."""
    out, mask_next = [], False
    for a in args:
        if mask_next:
            out.append("***")
        elif a.startswith(MASKED_SHORT) and len(a) > 2:
            out.append(a[:2] + "***")
        else:
            out.append(a)
        mask_next = a in MASKED_OPTS
    return redact(" ".join(out))


def net_hits(text):
    seen = []
    for m in NET.finditer(text or ""):
        s = redact(m.group(0))
        if s not in seen:
            seen.append(s)
    return seen


def expand(s, root):
    s = s.replace("${CLAUDE_PLUGIN_ROOT}", root or "").replace("$CLAUDE_PLUGIN_ROOT", root or "")
    s = s.replace("${CLAUDE_PROJECT_DIR}", project).replace("$CLAUDE_PROJECT_DIR", project)
    s = re.sub(r"\$\{HOME(?:[-:][^}]*)?\}", lambda m: home, s).replace("$HOME", home)
    if s.startswith("~/"):
        s = home + s[1:]
    return s


def path_candidates(command, args, root):
    """The absolute paths a hook's command and args may name: each word and each path-shaped
    piece, after expand(), with quotes stripped and ~/ expanded. files_named and names_project
    both read a hook through this one helper, so the two can never read it differently."""
    text = expand(command, root) + " " + " ".join(expand(a, root) for a in args)
    cands = set(re.findall(r"(?:~|/)[^\s\"';|&()<>]+", text))
    try:
        cands.update(shlex.split(text))
    except ValueError:
        cands.update(text.split())
    out = set()
    for c in cands:
        c = c.strip("\"'")
        if c.startswith("~/"):
            c = home + c[1:]
        if c.startswith("/"):
            out.add(c)
    return sorted(out)


def files_named(command, args, root):
    """Files a hook's command and args name, plus files beside each with the same name."""
    found = [c for c in path_candidates(command, args, root) if os.path.isfile(c)]
    extra = []
    for f in found:
        d, b = os.path.split(f)
        stem = os.path.splitext(b)[0]
        try:
            for n in os.listdir(d):
                p = os.path.join(d, n)
                if n != b and os.path.splitext(n)[0] == stem and os.path.isfile(p):
                    extra.append(p)
        except OSError:
            pass
    return sorted(set(found + extra))


def names_project(command, args, root):
    """True when a hook's command or args name the project folder or a path inside it."""
    raw = command + " " + " ".join(args)
    if "CLAUDE_PROJECT_DIR" in raw:
        return True
    for c in path_candidates(command, args, root):
        rp = os.path.realpath(c)
        if rp == project or rp.startswith(project + os.sep):
            return True
    return False


def plugin_net(root):
    hits = []
    for base in (os.path.join(root, "hooks"),):
        for dp, dn, fn in os.walk(base):
            dn[:] = [d for d in dn if d not in ("node_modules", ".git")]
            for n in fn:
                if os.path.splitext(n)[1] in CODE_EXT:
                    for h in net_hits(read_text(os.path.join(dp, n))):
                        if h not in hits:
                            hits.append(h)
    for h in net_hits(read_text(os.path.join(root, ".mcp.json"))):
        if h not in hits:
            hits.append(h)
    return hits


def matches_tool(matcher, tool):
    if matcher in (None, "", "*"):
        return True
    if matcher == tool:
        return True
    try:
        return re.fullmatch(matcher, tool) is not None
    except re.error:
        return False


def every_tool(matcher):
    """True for a matcher that catches any tool, such as *, .*, .+ or none at all."""
    return matches_tool(matcher, "ZeroeHookCheckNoSuchTool") and matches_tool(matcher, "mcp__no_such__tool")


def matches_bash(matcher):
    return not every_tool(matcher) and matches_tool(matcher, "Bash")


rows = []          # one per hook
plugin_flags = []  # (plugin, state, hits)
plugin_hits = {}   # plugin root -> hits


def add_hooks(hooks_obj, source, root, on, by_project=False):
    if not isinstance(hooks_obj, dict):
        return
    for event, groups in hooks_obj.items():
        if not isinstance(groups, list):
            continue
        for g in groups:
            if not isinstance(g, dict):
                continue
            matcher = g.get("matcher")
            for h in g.get("hooks") or []:
                if isinstance(h, dict):
                    rows.append({"event": event, "matcher": matcher, "source": source, "root": root,
                                 "on": on, "by_project": by_project, "hook": h})


# ---- settings files
# enabled is what Claude Code would switch on, project settings included, and is what the
# table shows. enabled_trusted leaves the project's own settings out unless
# --run-project-hooks is given: a repo's settings must not switch on a plugin this check runs.
enabled = {}
enabled_trusted = {}
read_from = []
for label, path, own in SETTINGS:
    d = read_json(path)
    if not isinstance(d, dict):
        continue
    read_from.append(path)
    add_hooks(d.get("hooks"), label, None, True)
    if isinstance(d.get("enabledPlugins"), dict):
        enabled.update(d["enabledPlugins"])
        if run_project or not own:
            enabled_trusted.update(d["enabledPlugins"])

# ---- installed plugins
inst = read_json(os.path.join(config, "plugins", "installed_plugins.json")) or {}
plugins = inst.get("plugins") if isinstance(inst, dict) else None
for name, entries in (plugins or {}).items():
    for e in (entries if isinstance(entries, list) else [entries]):
        if not isinstance(e, dict) or not e.get("installPath"):
            continue
        root = os.path.realpath(os.path.expanduser(e["installPath"]))
        on = enabled.get(name) is True
        # On only because the project's settings say so: its guards count as project guards.
        by_project = on and enabled_trusted.get(name) is not True
        hook_sources = []
        default = os.path.join(root, "hooks", "hooks.json")
        if os.path.isfile(default):
            hook_sources.append(read_json(default))
        manifest = read_json(os.path.join(root, ".claude-plugin", "plugin.json")) or {}
        mh = manifest.get("hooks") if isinstance(manifest, dict) else None
        for item in (mh if isinstance(mh, list) else [mh] if mh else []):
            if isinstance(item, str):
                p = os.path.realpath(os.path.join(root, item))
                if p != os.path.realpath(default) and os.path.isfile(p):
                    hook_sources.append(read_json(p))
            elif isinstance(item, dict):
                hook_sources.append(item)
        count = 0
        for hs in hook_sources:
            if isinstance(hs, dict):
                before = len(rows)
                add_hooks(hs.get("hooks", hs), "plugin " + name, root, on, by_project)
                count += len(rows) - before
        if count:
            read_from.append(root)
            plugin_hits[root] = plugin_net(root)
            state = "on, by project settings" if by_project else "on" if on else "off"
            plugin_flags.append((name, state, plugin_hits[root]))


# ---- flag and time
def run_once(argv, shell_cmd, env, cwd, payload, timeout):
    t0 = time.perf_counter()
    try:
        if argv is not None:
            p = subprocess.run(argv, input=payload, capture_output=True, cwd=cwd, env=env, timeout=timeout)
        else:
            p = subprocess.run(["/bin/sh", "-c", shell_cmd], input=payload, capture_output=True, cwd=cwd,
                               env=env, timeout=timeout)
        ms = (time.perf_counter() - t0) * 1000
        return ms, p.returncode, p.stdout.decode("utf-8", "replace")
    except subprocess.TimeoutExpired:
        return (time.perf_counter() - t0) * 1000, "timeout", ""
    except OSError as err:
        return None, "cannot run: " + err.strerror, ""


def verdict(rc, out):
    if rc == "timeout":
        return "TIMED OUT"
    if isinstance(rc, str):
        return rc.upper()
    if rc == 2:
        return "DENIES ls"
    try:
        d = json.loads(out.strip() or "{}")
        o = d.get("hookSpecificOutput") or {}
        dec = o.get("permissionDecision") or d.get("decision")
        if dec in ("ask",):
            return "ASKS on ls"
        if dec in ("deny", "block"):
            return "DENIES ls"
    except Exception:
        pass
    return ""


scratch = tempfile.mkdtemp(prefix="zeroe-hook-check.")
try:
    for r in rows:
        h = r["hook"]
        htype = h.get("type", "command")
        command = str(h.get("command") or h.get("url") or h.get("prompt") or "")
        args = [str(a) for a in h.get("args") or []] if isinstance(h.get("args"), list) else []
        r["type"] = htype
        r["command"] = command
        r["args"] = args
        r["only_when"] = h.get("if") or ""
        flags = []
        if r["on"] is False:
            flags.append("PLUGIN OFF")
        if r["by_project"]:
            flags.append("ON BY PROJECT SETTINGS")
        hits = net_hits(command + " " + " ".join(args))
        if htype == "http":
            hits = hits or ["http hook"]
        r["files"] = files_named(command, args, r["root"]) if htype == "command" else []
        for f in r["files"]:
            for x in net_hits(read_text(f)):
                if x not in hits:
                    hits.append(x)
        if hits:
            flags.append("NETWORK: " + ", ".join(hits[:4]))
        elif r["root"] and plugin_hits.get(r["root"]):
            flags.append("its plugin names a network tool or URL (see below)")
        in_project = htype == "command" and r["source"] not in PROJECT_SOURCES and names_project(command, args, r["root"])
        if in_project:
            flags.append("NAMES THE PROJECT")
        project_guard = r["source"] in PROJECT_SOURCES or r["by_project"] or in_project
        plugin_network = bool(r["root"] and plugin_hits.get(r["root"]))
        r["time"] = "-"
        guard = r["event"] == "PreToolUse" and matches_bash(r["matcher"]) and htype == "command"
        if guard and r["on"] and (hits or plugin_network):
            r["time"] = "not run: network"
        elif guard and r["on"] and project_guard and not run_project:
            r["time"] = "not run: project"
        elif guard and r["on"]:
            env = dict(os.environ)
            # Without --run-project-hooks, a guard is not trusted with the project: it gets the
            # empty scratch folder as its project, so it cannot reach project files that way.
            env["CLAUDE_PROJECT_DIR"] = project if run_project else scratch
            if r["root"]:
                env["CLAUDE_PLUGIN_ROOT"] = r["root"]
            payload = json.dumps({
                "session_id": "zeroe-hook-check", "transcript_path": "/dev/null", "cwd": scratch,
                "permission_mode": "default", "hook_event_name": "PreToolUse", "tool_name": "Bash",
                "tool_input": {"command": SAMPLE, "description": "List files"}, "tool_use_id": "zeroe-hook-check",
            }).encode()
            try:
                timeout = min(float(h.get("timeout") or 10), 10.0)
            except (TypeError, ValueError):
                timeout = 10.0
            argv = [expand(command, r["root"])] + [expand(a, r["root"]) for a in args] if args else None
            times, last = [], ""
            for _ in range(RUNS):
                ms, rc, out = run_once(argv, command, env, scratch, payload, timeout)
                last = verdict(rc, out)
                if ms is None:
                    break
                times.append(ms)
            if times:
                mid = statistics.median(times)
                r["time"] = "%d ms" % round(mid)
                if mid > SLOW_MS:
                    flags.append("SLOW")
            if last:
                flags.append(last)
        elif r["event"] == "PreToolUse" and every_tool(r["matcher"]) and r["on"]:
            r["time"] = "not run: every tool"
        r["flags"] = flags
finally:
    shutil.rmtree(scratch, ignore_errors=True)


# ---- print
def short(r):
    cmd = expand(r["command"], r["root"])
    if r["root"]:
        cmd = cmd.replace(r["root"] + "/", "")
    cmd = cmd.replace(home + "/", "~/")
    # Secrets come out before the text is cut short, so a cut never leaves half a token showing.
    cmd = redact(cmd)
    if r["type"] == "command" and not r["args"] and re.match(r"\s*(if|case|for|while|\[)\b", r["command"]):
        named = [f.replace(home + "/", "~/") for f in r.get("files", [])]
        cmd = "inline shell" + (", runs " + named[0] if named else "")
    elif r["type"] == "command" and len(cmd) > 60:
        try:
            first = shlex.split(cmd)[0]
        except (ValueError, IndexError):
            first = cmd.split()[0] if cmd.split() else cmd
        cmd = (first if len(first) <= 57 else "..." + first[-54:]) + " ..."
    if r["args"]:
        cmd += " " + redact_args(r["args"])
    if r["type"] != "command":
        cmd = r["type"] + ": " + cmd
    cmd = re.sub(r"\s+", " ", cmd)
    return cmd if len(cmd) <= 70 else cmd[:67] + "..."


table = [("EVENT", "MATCHER", "FROM", "HOOK", "ONLY WHEN", "TIME", "FLAGS")]
for r in rows:
    table.append((r["event"], r["matcher"] if r["matcher"] not in (None, "") else "(all)", r["source"], short(r),
                  redact(r["only_when"]) or "-", r["time"], "; ".join(r["flags"]) or "-"))
widths = [max(len(str(row[i])) for row in table) for i in range(len(table[0]) - 1)]
print("Hooks on this Mac")
print("Read from: " + (", ".join(p.replace(home + "/", "~/") for p in read_from) or "nothing found"))
print("Project: " + project.replace(home + "/", "~/"))
print()
for row in table:
    print("  ".join(str(c).ljust(widths[i]) for i, c in enumerate(row[:-1])) + "  " + str(row[-1]))
print()
slow = [r for r in rows if "SLOW" in r["flags"]]
net = [r for r in rows if any(f.startswith("NETWORK") for f in r["flags"])]
timed = [r for r in rows if r["time"].endswith("ms")]
print("%d hooks. %d Bash guards timed with `%s` (middle of %d runs). %d over %d ms. %d name a network tool or a URL."
      % (len(rows), len(timed), SAMPLE, RUNS, len(slow), SLOW_MS, len(net)))
if any(r["time"] == "not run: every tool" for r in rows):
    print('TIME "not run: every tool": a PreToolUse hook on every tool. It is not a Bash guard, so this check does not run it.')
if any(r["time"] == "not run: project" for r in rows):
    print('TIME "not run: project": a Bash guard from this project\'s own settings, from a plugin only they switch on,')
    print('  or one that names a file in the project. It runs only with --run-project-hooks, once you trust this repo.')
if any(r["time"] == "not run: network" for r in rows):
    print('TIME "not run: network": a Bash guard flagged NETWORK, or one in a plugin flagged NETWORK. This check never')
    print('  runs it, even with --run-project-hooks.')
print('TIME "-": not a Bash guard, or its plugin is off. Never run by this check.')
if plugin_flags:
    print()
    print("Plugins with hooks:")
    for name, state, hits in plugin_flags:
        print("  %s (%s)%s" % (name, state, ("  NETWORK: " + ", ".join(hits[:6])) if hits else ""))
if net or any(h for _, _, h in plugin_flags):
    print()
    print("Check each NETWORK flag: does it send data off this Mac? Leave it on only if the person agrees.")
PY
