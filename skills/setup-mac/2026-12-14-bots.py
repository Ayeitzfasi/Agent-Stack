#!/usr/bin/env python3
"""Offer, install and trust the two shared Orca bots (decision 116).
Use plan [--agent codex|claude] to print missing cards. The owner accepts each.
Use install [--shared] or trust with --dry-run to preview changes. Existing
--project owner/name calls give migration advice and never change a bot.

Options for every command: --definitions <file> (default: bots/2026-12-14-bots.json in the kit).
Folders: ORCA_BOTS_DIR (default ~/.orca/bots), ZEROE_AGENTIC_DIR (default ~/.zeroe-agentic).
Exit 0 done; 2 wrong arguments, or a definitions file that is missing, unreadable or wrong; 3 Orca did
not answer; 4 the profile cannot be read or written. On 2, 3 and 4 nothing has been changed.
"""
import argparse
import hashlib
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

KIT_ROOT = Path(__file__).resolve().parents[2]
DEFINITIONS = KIT_ROOT / "bots" / "2026-12-14-bots.json"
NAME_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}")   # profile.py's BOT_NAME_RE, its twin
REPO_RE = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")
SHA12_RE = re.compile(r"[0-9a-f]{12}")
MARKER_RE = re.compile(r"^<!-- zeroe-agentic bot: ([A-Za-z0-9._-]+), kit (\S+?)[.,] ")
TRUSTED_MAX = 20
ORCA_TIMEOUT = 30
TEXT_KEYS = ("purpose", "watches", "does", "reports", "agent", "effort")


class Refused(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


def kit_version():
    """The installed kit's commit: its plugin folder is named after the first 12 hex characters."""
    name = KIT_ROOT.name
    return name if name == "local" or SHA12_RE.fullmatch(name) else "checkout"


def plain_name(name, what):
    if not isinstance(name, str) or not NAME_RE.fullmatch(name):
        raise Refused(2, "%s is not a plain bot name (letters, digits, . _ -, at most 64): %r"
                      % (what, str(name)[:80]))
    return name


def load_definitions(path):
    """The definitions, checked whole, with each SOUL's text read. Refused(2) on anything wrong."""
    path = Path(path)
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise Refused(2, "The definitions file is missing: %s" % path)
    except (OSError, UnicodeDecodeError) as e:
        raise Refused(2, "The definitions file cannot be read (%s): %s" % (e.__class__.__name__, path))
    except ValueError:
        raise Refused(2, "The definitions file is not valid JSON: %s" % path)
    bots = data.get("bots") if isinstance(data, dict) else None
    if not isinstance(bots, list) or not bots:
        raise Refused(2, "The definitions file has no list of bots: %s" % path)
    root = path.resolve().parent.parent
    seen, out = set(), []
    for i, b in enumerate(bots):
        if not isinstance(b, dict):
            raise Refused(2, "Definition %d is not an object" % i)
        name = plain_name(b.get("name"), "Definition %d's name" % i)
        if name in seen:
            raise Refused(2, "Definition %s appears twice" % name)
        seen.add(name)
        for key in TEXT_KEYS:
            v = b.get(key)
            if not isinstance(v, str) or not v.strip() or "\n" in v or len(v) > 400:
                raise Refused(2, "Definition %s: %s must be one line of text" % (name, key))
        models = b.get("models")
        if (b["agent"] not in ("codex", "claude") or not isinstance(models, dict)
                or any(not isinstance(models.get(tool), str) or not NAME_RE.fullmatch(models[tool])
                       for tool in ("codex", "claude"))):
            raise Refused(2, "Definition %s needs an agent and both model ids" % name)
        if name not in ("orchestrator", "knowledge") or b.get("perProject"):
            raise Refused(2, "Only the two shared bots belong in the kit definitions")
        soul = b.get("soul")
        if not isinstance(soul, str) or soul.startswith("/") or ".." in Path(soul).parts:
            raise Refused(2, "Definition %s: soul must be a path inside the kit" % name)
        try:
            text = (root / soul).read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError) as e:
            raise Refused(2, "Definition %s: its SOUL.md cannot be read (%s): %s"
                          % (name, e.__class__.__name__, soul))
        entry = dict(b, name=name, soulText=text)
        out.append(entry)
    return out


def orca_bots():
    """{name: entry} from `orca bot list --json`. Refused(3) when Orca does not answer."""
    try:
        r = subprocess.run(["orca", "bot", "list", "--json"], capture_output=True, text=True,
                           timeout=ORCA_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise Refused(3, "Orca did not answer 'orca bot list --json' (%s)" % e.__class__.__name__)
    if r.returncode != 0:
        raise Refused(3, "Orca did not answer 'orca bot list --json' (exit %d): %s"
                      % (r.returncode, (r.stderr or "").strip()[:200]))
    try:
        data = json.loads(r.stdout)
    except ValueError:
        raise Refused(3, "Orca's 'bot list --json' answer is not JSON")
    if isinstance(data, dict):
        data = data.get("bots", data.get("result"))
        if isinstance(data, dict):
            data = data.get("bots")
    if not isinstance(data, list):
        raise Refused(3, "Orca's 'bot list --json' answer holds no list of bots")
    out = {}
    for e in data:
        if isinstance(e, dict) and isinstance(e.get("name"), str) and NAME_RE.fullmatch(e["name"]):
            out[e["name"]] = e
    return out


def offer_command(d, name, requested):
    tools = [tool for tool in ("codex", "claude") if shutil.which(tool)]
    if not tools or (requested and requested not in tools):
        raise Refused(2, "The selected tool is unavailable. Check Codex or Claude Code on PATH.")
    agent = requested or (d["agent"] if d["agent"] in tools else tools[0])
    parts = ["orca", "bot", "create", "--offer", "--name", name, "--purpose", d["purpose"],
             "--agent", agent, "--model", d["models"][agent], "--effort", d["effort"],
             "--watches", d["watches"], "--does", d["does"], "--reports", d["reports"]]
    return " ".join(shlex.quote(p) for p in parts)


def cmd_plan(defs, args):
    wanted = [(d["name"], d) for d in defs]
    existing = orca_bots()
    for name in sorted(existing):
        if name.startswith("pm-"):
            print("%s: if this is a legacy project bot, it is no longer needed. "
                  "Keep it until the run has transferred. Only the owner may remove it "
                  "in Orca Home > Bots after saving its notes and stopping its schedule." % name)
    missing = [(n, d) for n, d in wanted if n not in existing]
    for n, d in wanted:
        if n in existing:
            current = existing[n].get("agent")
            print("exists: %s (%s)" % (n, current or "tool unknown"))
            if current in ("claude", "codex"):
                print("Keep this bot on %s. Use install to refresh its SOUL.md." % current)
    if not missing:
        print("No kit bot is missing: every one is in 'orca bot list'.")
        return 0
    print("Run each line in a bot's chat; each proposes a card, and the owner presses Create bot:")
    for n, d in missing:
        print(offer_command(d, n, args.agent))
    return 0


# ----- install -----

def bots_dir():
    return Path(os.environ.get("ORCA_BOTS_DIR") or Path(os.path.expanduser("~")) / ".orca" / "bots")


def marker_line(name, body):
    return ("<!-- zeroe-agentic bot: %s, kit %s. Setup's bots.py install rewrites this file from the "
            "kit if unchanged. sha256=%s -->" % (name, kit_version(), hashlib.sha256(body.encode()).hexdigest()))


def kit_soul(d):
    text = d["soulText"]
    if not text.endswith("\n"):
        text += "\n"
    body = text + "\n"
    return body + marker_line(d["name"], body) + "\n"


def first_line(text):
    for line in text.splitlines():
        if line.strip():
            return line.strip()
    return ""


def orca_first(text, d, bot):
    """Recognize an unchanged card scaffold and the two legacy first SOUL.md forms."""
    card = (
        f"# {bot}\n\n{d['purpose']}\n\n"
        "## How I work\n\n"
        f"- Watches: {d['watches']}\n"
        f"- Does: {d['does']}\n"
        f"- Reports: {d['reports']}\n\n"
        "## Never\n\n"
        "- Change anything (comments, labels, pull requests, posts anywhere but here) until my owner "
        "says I can. I start by reading and reporting only.\n"
    )
    if text == card:
        return True
    # Removing the kit marker opts out, even when the first paragraph is
    # still the card purpose. Preserve personal notes below that paragraph.
    if first_line(text).lstrip("# ").strip() == d["purpose"].strip():
        return len(text.strip().splitlines()) == 1
    lines = [l.strip() for l in text.splitlines() if l.strip()]
    return (len(lines) == 2 and lines[0] == "# " + bot
            and lines[1].startswith("Describe %s here:" % bot))


def unchanged_soul(text, bot):
    """Only refresh a verified kit body. Old markers did not protect edits."""
    legacy = {
        "knowledge": "2a9f3b0f084033632d7218f3ffb49ff6844a938a7fd02d951f70a89639e23f76",
        "orchestrator": "41d68bff733491a92ff06cc4aef47b1ceb1ce43d3ddacd45765e810631c7130c",
    }
    body, _, marker = text.removesuffix("\n").rpartition("\n")
    match = MARKER_RE.match(marker)
    if not match or match[1] != bot:
        return False
    digest = re.search(r" sha256=([0-9a-f]{64}) -->$", marker)
    expected = digest[1] if digest else legacy.get(bot)
    return hashlib.sha256((body + "\n").encode()).hexdigest() == expected


def write_atomic(path, text, mode):
    fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix=".%s." % path.name, suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, mode)
        os.replace(tmp, str(path))
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def install_one(bot, d, dry_run):
    """(what, detail). what: write, update, current, left, skip."""
    folder = bots_dir() / bot
    soul = folder / "SOUL.md"
    if folder.is_symlink() or not folder.is_dir():
        return "skip", "no bot folder at %s" % folder
    if soul.is_symlink():
        return "left", "SOUL.md is a link; not followed"
    new = kit_soul(d)
    mode = 0o644
    if soul.exists():
        try:
            old = soul.read_text(encoding="utf-8")
            mode = soul.stat().st_mode & 0o777
        except (OSError, UnicodeDecodeError) as e:
            return "left", "SOUL.md cannot be read (%s)" % e.__class__.__name__
        if old == new:
            return "current", "already the kit's SOUL.md"
        if unchanged_soul(old, bot):
            what = "update"
        elif orca_first(old, d, bot):
            what = "write"
        else:
            return "left", "custom or unverified SOUL.md; compare and merge by hand"
    else:
        what = "write"
    if not dry_run:
        try:
            write_atomic(soul, new, mode)
        except OSError as e:
            return "left", "could not write (%s)" % e.__class__.__name__
    return what, "kit bot %s, kit %s" % (d["name"], kit_version())


def cmd_install(defs, args):
    existing = orca_bots()
    todo = [(d["name"], d) for d in defs if d["name"] in existing]
    if not todo:
        print("No kit bot exists yet: run 'plan' and accept the cards first.")
        return 0
    verb = {"write": "would write", "update": "would update"} if args.dry_run else {}
    left = 0
    for bot, d in todo:
        what, detail = install_one(bot, d, args.dry_run)
        left += what == "left"
        print("%s: %s (%s)" % (verb.get(what, what), bot, detail))
    if left:
        print("%d SOUL.md left as it is. Compare it with the kit's copy and merge by hand." % left)
    return 0


# ----- trust -----

def profile_path():
    base = os.environ.get("ZEROE_AGENTIC_DIR") or Path(os.path.expanduser("~")) / ".zeroe-agentic"
    return Path(base) / "profile.json"


def cmd_trust(defs, args):
    wanted = [d["name"] for d in defs]
    path = profile_path()
    if path.is_symlink():
        raise Refused(4, "The profile is a link; not followed: %s" % path)
    data = {}
    if path.exists():
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, UnicodeDecodeError, ValueError) as e:
            raise Refused(4, "The profile cannot be read (%s): %s" % (e.__class__.__name__, path))
        if not isinstance(data, dict):
            raise Refused(4, "The profile is not a JSON object: %s" % path)
    trusted = data.get("trustedBots", [])
    if not isinstance(trusted, list):
        raise Refused(4, "trustedBots in the profile is not a list; fix it by hand first")
    existing = orca_bots()
    add = [n for n in wanted if n in existing and n not in trusted]
    for n in wanted:
        if n not in existing:
            print("not trusted: %s (not in 'orca bot list')" % n)
    if not add:
        print("No change: every kit bot that exists is already in trustedBots.")
        return 0
    if len(trusted) + len(add) > TRUSTED_MAX:
        raise Refused(4, "trustedBots would hold more than %d names" % TRUSTED_MAX)
    if data.get("setupRepo"):
        print("trustedBots stays in this Mac's local profile even with setupRepo.")
    for n in add:
        print("%s: %s" % ("would trust" if args.dry_run else "trusted", n))
    if args.dry_run:
        return 0
    if "trustedBots" in data:
        data["trustedBots"] = trusted + add
    else:
        data = dict(data, trustedBots=add)
    try:
        if not path.parent.exists():
            os.makedirs(str(path.parent), mode=0o700)
        mode = (path.stat().st_mode & 0o777) if path.exists() else 0o600
        write_atomic(path, json.dumps(data, indent=2, ensure_ascii=False) + "\n", mode)
    except OSError as e:
        raise Refused(4, "The profile cannot be written (%s): %s" % (e.__class__.__name__, path))
    return 0


def main(argv):
    p = argparse.ArgumentParser(prog="2026-12-14-bots.py", description=__doc__.split("\n")[0])
    p.add_argument("--definitions", default=str(DEFINITIONS))
    sub = p.add_subparsers(dest="cmd")
    sp = sub.add_parser("plan")
    sp.add_argument("--project")
    sp.add_argument("--agent", choices=("codex", "claude"))
    si = sub.add_parser("install")
    scope = si.add_mutually_exclusive_group()
    scope.add_argument("--project")
    scope.add_argument("--shared", action="store_true")
    si.add_argument("--dry-run", action="store_true")
    st = sub.add_parser("trust")
    st.add_argument("--project")
    st.add_argument("--dry-run", action="store_true")
    for s in (sp, si, st):
        s.add_argument("--definitions", default=argparse.SUPPRESS)
    args = p.parse_args(argv)
    if not args.cmd:
        p.print_help()
        return 2
    try:
        defs = load_definitions(args.definitions)
        if args.project is not None:
            if not REPO_RE.fullmatch(args.project):
                raise Refused(2, "Expected --project owner/name")
            print("No project bot is needed. Use the project's orchestrator chat and run. "
                  "Existing bots and trust are unchanged.")
            return 0
        return {"plan": cmd_plan, "install": cmd_install, "trust": cmd_trust}[args.cmd](defs, args)
    except Refused as e:
        print("REFUSED: %s" % e, file=sys.stderr)
        return e.code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
