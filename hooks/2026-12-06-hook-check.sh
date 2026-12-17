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
# files beside those with the same name, plugin hook code and .mcp.json. Report one decision
# per plugin or app. Keep even loopback guards out of timing. A helper script reached some
# other way, for example a path built at run time or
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
# Any uncertain destination keeps the whole plugin in the review.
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

exec python3 -I - "$project" "$run_project" "$0" <<'PY'
import hashlib, json, os, re, shlex, shutil, statistics, subprocess, sys, tempfile, time
from pathlib import Path

project = os.path.realpath(sys.argv[1])
run_project = sys.argv[2] == "1"
kit_hooks = Path(sys.argv[3]).resolve().parent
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
    r"|[a-z][\w+.-]*://[^\s\"'`)>]+|/dev/(?:tcp|udp)/", re.I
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
            data = f.read(limit + 1)
        if len(data) <= limit and b"\0" not in data:
            return data.decode("utf-8")
    except (OSError, UnicodeError):
        pass
    return None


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


# Deliberately narrow. Do not infer a destination from a substring of a URL,
# a variable, an option value, or the first address of several.
LOOPBACK = r"(?:localhost|127(?:\.(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}|\[::1\])"
LOCAL_URL = re.compile(r"https?://" + LOOPBACK + r"(?::([0-9]{1,5}))?(?:/[a-z0-9_./~-]*)?", re.I | re.ASCII)
# For the review explanation only. A variable port never makes a script safe to run.
PORT = r"(?:[0-9]{1,5}|\$(?:\w+|\{\w+\}))"
REVIEW_URL = re.compile(r"https?://(" + LOOPBACK + r")(?::" + PORT + r")?(?:[/?#].*)?", re.I | re.ASCII)
REVIEW_SOCKET = re.compile(r"(" + LOOPBACK + r")/" + PORT + r"""(?=$|[\s"';&|)])""", re.I | re.ASCII)
ORCA_SCRIPT = os.path.join(home, ".orca", "agent-hooks", "claude-hook.sh")
SHELLS = {"/bin/sh", "/bin/bash", "/bin/zsh"}


def local_url(value):
    match = LOCAL_URL.fullmatch(value)
    return bool(match and (not match[1] or 0 < int(match[1]) <= 65535))


def local_command(text, *, explain=False):
    """Strict for local classification. For review text only, allow ports and payloads from shell variables."""
    try:
        words = shlex.split(text)
    except ValueError:
        return False
    if not words:
        return False
    if explain and words[0] == "wget":
        targets = [word for word in words[1:] if word not in ("-q", "--quiet")]
        return bool(targets) and all(REVIEW_URL.fullmatch(word) for word in targets)
    if words[0] not in ("curl", "/usr/bin/curl"):
        return False
    urls = 0
    args = iter(words[1:])
    for word in args:
        if local_url(word) or (explain and REVIEW_URL.fullmatch(word)):
            urls += 1
        elif re.fullmatch(r"-[fsSq]+|--(?:silent|fail|show-error)", word):
            continue
        else:
            value = next(args, None)
            if value is None:
                return False
            if word in ("-X", "--request") and (explain or value == "POST"):
                continue
            if word in ("-d", "--data", "--data-binary") and (explain or value == "@-"):
                continue
            if word in ("-H", "--header") and (explain or value.lower() == "content-type: application/json"):
                continue
            if word in ("-m", "--max-time", "--connect-timeout") and (explain or value.isdigit()):
                continue
            if explain and word in ("--data-raw", "--json", "--noproxy", "-o", "--output"):
                continue
            return False
    return urls > 0


def app_name(command, htype, files, inline_hits):
    if htype == "http":
        match = URL.fullmatch(command)
        return match.group(2) if match and match.group(2) else "unknown HTTP hook"
    if htype != "command":
        return str(htype)
    # A wrapper's first word may be a shell keyword. Use all the scripts it names.
    names = []
    for path in files:
        if path in SHELLS:
            continue
        # Input helpers affect the scan and digest, but need no separate Orca label.
        if ORCA_SCRIPT in files and path in ("/bin/cat", "/dev/stdin"):
            continue
        if path == ORCA_SCRIPT:
            names.insert(0, "Orca")
        elif Path(path).suffix in CODE_EXT or os.access(path, os.X_OK):
            name = os.path.basename(path)
            names.append(name if name != "Orca" else "script named Orca")
    if names:
        if "Orca" in names and inline_hits:
            names.append("inline command")
        return " + ".join(names)
    try:
        program = os.path.basename(shlex.split(command)[0])
        if re.fullmatch(r"[\w.-]+", program) and program not in ("if", "case", "for", "while", "until"):
            return program if program != "Orca" else "command named Orca"
    except (ValueError, IndexError):
        pass
    return "inline shell"


reviews = {}
UNKNOWN = "cannot verify destination"


def review_hosts(parts):
    """Describe literal hosts in a shell hook. Never change its review or timing decision."""
    hosts = set()
    for text in parts:
        if text is None:
            return None
        for line in re.sub(r"\\\r?\n", " ", text).splitlines():
            # Inspect every endpoint before redaction. A second host or an
            # unreadable target anywhere rules out the loopback explanation.
            for token in NET.finditer(line):
                word = token.group()
                tail = line[token.end():]
                if "://" in word:
                    match = REVIEW_URL.fullmatch(word.rstrip(";"))
                    if not match or word.count("://") != 1:
                        return None
                    hosts.add(match[1])
                elif word.startswith("/dev/"):
                    match = REVIEW_SOCKET.match(tail)
                    if not match:
                        return None
                    hosts.add(match[1])
                elif word in ("curl", "wget"):
                    request = re.split(r"[;|)]|\s+\d*>", tail, maxsplit=1)[0]
                    if not local_command(word + request, explain=True):
                        return None
                else:
                    return None
    return hosts or None


def record(label, evidence, hits=(), local=False, count=0, hosts=None):
    group = reviews.setdefault(label, {"hits": [], "local": False, "count": 0, "digest": hashlib.sha256(),
                                       "hosts": set(), "orca_events": set()})
    if hits and group["hosts"] is not None:
        if hosts:
            group["hosts"].update(hosts)
        else:
            group["hosts"] = None
    # A path, argument or hook body can change without changing the redacted display.
    group["digest"].update(json.dumps(evidence, sort_keys=True).encode() + b"\0")
    group["count"] += count
    group["local"] |= local
    for hit in hits:
        if hit not in group["hits"]:
            group["hits"].append(hit)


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
    return found, sorted(set(found + extra))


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


def local_script(text):
    if not text:
        return False
    # Only a single literal request, optionally preceded by a shell shebang.
    body = re.sub(r"^#!/bin/(?:ba)?sh\n", "", text).strip()
    return "\n" not in body and local_command(body)


def file_hits(path, text, kit):
    if text is None:
        return [UNKNOWN]
    if kit and Path(path).name == "2026-12-06-session-register.sh":
        # These are the register's two Git URL grammar lines. An actual ssh
        # command, even in the register, must still reach the scanner.
        text = text.replace("scheme://[user@]host[:port]/.../owner/name[.git]   scheme http, https, ssh, git, git+ssh, ssh+git", "")
        text = text.replace("http|https|ssh|git|git+ssh|ssh+git)", "")
    return net_hits(text)


def plugin_net(root, label, kit):
    base = Path(root) / "hooks"
    files = []
    if base.exists():
        for dp, dn, fn in os.walk(base, onerror=lambda e: record(label, "unreadable", [UNKNOWN])):
            dn[:] = [d for d in dn if d not in ("node_modules", ".git")]
            for n in fn:
                path = Path(dp) / n
                if path == base / "hooks.json" or path.suffix not in CODE_EXT:
                    continue
                # Unregistered tools and test fixtures in the reviewed kit mention
                # network commands. Still scan any named file, including these.
                if kit and path.parent == base and ("-test-" in n or n in (
                        "2026-12-06-hook-check.sh", "2026-12-06-guard-hard-rules.sh")):
                    reference = read_text(kit_hooks / n)
                    if reference is not None and read_text(path) == reference:
                        continue
                files.append(path)
    mcp = Path(root) / ".mcp.json"
    if mcp.exists():
        files.append(mcp)
    for path in sorted(files):
        text = read_text(path)
        local = local_script(text)
        record(label, [str(path), text], [] if local else file_hits(path, text, kit), local=local)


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
plugin_labels = {}   # plugin root -> group in the review


def add_hooks(hooks_obj, source, root, on, by_project=False):
    label = plugin_labels.get(root, source)
    if hooks_obj is None and root is None:
        return
    if not isinstance(hooks_obj, dict):
        record(label, hooks_obj, [UNKNOWN])
        return
    for event, groups in hooks_obj.items():
        if not isinstance(groups, list):
            record(label, groups, [UNKNOWN])
            continue
        for g in groups:
            if not isinstance(g, dict) or not isinstance(g.get("hooks"), list):
                record(label, g, [UNKNOWN])
                continue
            matcher = g.get("matcher")
            for h in g["hooks"]:
                if not isinstance(h, dict):
                    record(label, h, [UNKNOWN])
                else:
                    rows.append({"event": event, "matcher": matcher, "source": source, "root": root,
                                 "on": on, "by_project": by_project, "hook": h})


# ---- settings files
# enabled is what Claude Code would switch on, project settings included, and is what the
# table shows. enabled_trusted leaves the project's own settings out unless
# --run-project-hooks is given: a repo's settings must not switch on a plugin this check runs.
enabled = {}
enabled_trusted = {}
read_from = []
seen_settings = set()
for label, path, own in SETTINGS:
    # User settings come first. The home project and symlinks can name the very same file.
    try:
        info = os.stat(path)
    except OSError:
        if os.path.lexists(path):
            record(label, None, [UNKNOWN])
        continue
    identity = (info.st_dev, info.st_ino)
    if identity in seen_settings:
        continue
    seen_settings.add(identity)
    d = read_json(path)
    if not isinstance(d, dict):
        if os.path.lexists(path):
            record(label, None, [UNKNOWN])
        continue
    read_from.append(path)
    add_hooks(d.get("hooks"), label, None, True)
    if isinstance(d.get("enabledPlugins"), dict):
        enabled.update(d["enabledPlugins"])
        if run_project or not own:
            enabled_trusted.update(d["enabledPlugins"])

# ---- installed plugins
index = os.path.join(config, "plugins", "installed_plugins.json")
inst = read_json(index)
plugins = inst.get("plugins") if isinstance(inst, dict) else None
if not isinstance(plugins, dict):
    if os.path.lexists(index):
        record("plugin list", None, [UNKNOWN])
    plugins = {}
for name, entries in plugins.items():
    for e in (entries if isinstance(entries, list) and entries else [entries]):
        if (not isinstance(e, dict) or not isinstance(e.get("installPath"), str)
                or not e["installPath"] or "\0" in e["installPath"]):
            record(name + (" (off)" if enabled.get(name) is False else " (unknown)"), e, [UNKNOWN])
            continue
        root = os.path.realpath(os.path.expanduser(e["installPath"]))
        on = enabled.get(name) is True
        # On only because the project's settings say so: its guards count as project guards.
        by_project = on and enabled_trusted.get(name) is not True
        state = "on, by project settings" if by_project else "on" if on else "off"
        label = "%s (%s)" % (name, state)
        plugin_labels[root] = label
        kit = name == "zeroe-agentic@zeroe"
        hook_sources = []
        if not os.path.isdir(root):
            record(label, root, [UNKNOWN])
        default = os.path.join(root, "hooks", "hooks.json")
        if os.path.lexists(default):
            hook_sources.append(read_json(default))
        metadata = os.path.join(root, ".claude-plugin", "plugin.json")
        manifest = read_json(metadata)
        if os.path.lexists(metadata) and not isinstance(manifest, dict):
            record(label, None, [UNKNOWN])
        mh = manifest.get("hooks") if isinstance(manifest, dict) else None
        for item in (mh if isinstance(mh, list) else [mh] if mh else []):
            if isinstance(item, str) and "\0" not in item:
                p = os.path.realpath(os.path.join(root, item))
                if p != os.path.realpath(default) or not os.path.isfile(p):
                    hook_sources.append(read_json(p))
            else:
                hook_sources.append(item)
        count = 0
        for hs in hook_sources:
            if isinstance(hs, dict):
                before = len(rows)
                add_hooks(hs.get("hooks", hs), "plugin " + name, root, on, by_project)
                count += len(rows) - before
                if len(rows) > before:
                    continue
            record(label, hs, [UNKNOWN])
        if count:
            read_from.append(root)
            record(label, root)
            if kit:
                # A familiar plugin name alone cannot establish that its hooks are ours.
                shipped = read_json(kit_hooks / "hooks.json")
                same = shipped is not None and hook_sources == [shipped]
                record(label, same, [] if same else [UNKNOWN], local=same)
            plugin_net(root, label, kit)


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
        htype = str(h.get("type", "command"))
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
        label = plugin_labels.get(r["root"])
        raw = " ".join([command, *args])
        hits = net_hits(raw)
        inline_hits = bool(hits)
        parts = [raw]
        local = False
        if htype == "http":
            local = local_url(command) and command == h.get("url") and not h.get("args") and not h.get("command")
            hits = hits or [UNKNOWN]
        elif htype == "command":
            local = local_command(raw) and isinstance(h.get("args", []), list)
            if not h.get("command") or h.get("url") or not isinstance(h.get("args", []), list):
                local = False
                hits.append(UNKNOWN)
        else:
            hits = hits or [UNKNOWN]
        if local:
            hits = []
        # Scan same-stem siblings too, but only name scripts the command itself mentions.
        named, r["files"] = files_named(command, args, r["root"]) if htype == "command" else ([], [])
        evidence = [r["event"], r["matcher"], h]
        for f in r["files"]:
            text = read_text(f)
            evidence.append([f, text])
            if f not in SHELLS:
                parts.append(text)
            if f == ORCA_SCRIPT:
                # Keep the shell wrapper in review even if its only visible target is local.
                hits.extend(net_hits(text) or [UNKNOWN])
            elif local_script(text):
                local = True
            else:
                hits.extend(file_hits(f, text, r["source"] == "plugin zeroe-agentic@zeroe"))
        if htype == "command" and not r["files"] and any(
                key in raw for key in ("CLAUDE_PLUGIN_ROOT", "CLAUDE_PROJECT_DIR")):
            hits.append(UNKNOWN)
        hosts = None
        if not label and (hits or local):
            label = r["source"] + " / " + app_name(command, htype, named, inline_hits)
            if hits and htype == "command":
                hosts = review_hosts(parts)
                if not hosts and (r["files"] or any("://" in hit for hit in hits)):
                    hits.append(UNKNOWN)
            if local and not hits:
                label += " (loopback)"
        if label:
            record(label, evidence, hits, local, count=1, hosts=hosts)
            if not r["root"] and ORCA_SCRIPT in named:
                reviews[label]["orca_events"].add(r["event"])
        r["network"] = bool(hits or local)
        if r["network"]:
            flags.append("see summary")
        r["flags"] = flags

    # Decide timing only after seeing every hook in the plugin, including later events.
    for r in rows:
        h, htype, command, args, flags = (r[key] for key in ("hook", "type", "command", "args", "flags"))
        plugin_network = bool(r["root"] and reviews[plugin_labels[r["root"]]]["hits"])
        if plugin_network and not r["network"]:
            flags.append("its plugin names a network tool or URL (see below)")
        in_project = htype == "command" and r["source"] not in PROJECT_SOURCES and names_project(command, args, r["root"])
        if in_project:
            flags.append("NAMES THE PROJECT")
        project_guard = r["source"] in PROJECT_SOURCES or r["by_project"] or in_project
        r["time"] = "-"
        guard = r["event"] == "PreToolUse" and matches_bash(r["matcher"]) and htype == "command"
        if guard and r["on"] and (r["network"] or plugin_network):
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
net = [r for r in rows if r["network"]]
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
for kind, title in (("quiet", "Plugins with no network flags"), ("local", "Local hooks"),
                    ("review", "Check these plugins and apps")):
    lines = []
    for label, group in sorted(reviews.items()):
        hits = group["hits"]
        if kind != ("review" if hits else "local" if group["local"] else "quiet"):
            continue
        line = "  " + " ".join(redact(label).split())
        if hits:
            if group["hosts"]:
                addresses = sorted(group["hosts"])
                noun = "address" if len(addresses) == 1 else "addresses"
                verb = "was" if len(addresses) == 1 else "were"
                line += ("  NETWORK: Only this Mac's own %s (%s) %s found."
                         % (noun, ", ".join(addresses), verb))
                if not group["orca_events"]:
                    line += " Please confirm this hook may stay on."
            else:
                line += "  NETWORK: " + ", ".join(hits)
            events = group["orca_events"]
            if events:
                when = ("when a session starts and before tool use"
                        if {"SessionStart", "PreToolUse"} <= events else "for the events listed above")
                line += "  Claude Code is set to call the Orca script %s." % when
                line += " Review what the script sends and where before approving it."
            elif UNKNOWN in hits and not group["hosts"]:
                line += "  Review what this hook sends and where before approving it."
            line += " (%d hook%s, %s)" % (group["count"], "" if group["count"] == 1 else "s",
                                          group["digest"].hexdigest()[:16])
        elif group["local"]:
            line += "  stays on this Mac"
        lines.append(line)
    if lines:
        print("\n" + title + ":")
        print("\n".join(lines))
        if kind == "review":
            print("Check each NETWORK flag: does it send data off this Mac? Leave it on only if the person agrees.")
PY
