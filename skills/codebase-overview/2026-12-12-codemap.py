#!/usr/bin/env python3
"""Write a short map of a repo into docs/CODEMAP.md, or check that the map is current.

Usage:
  python3 -I 2026-12-12-codemap.py [REPO]           write or refresh REPO/docs/CODEMAP.md
  python3 -I 2026-12-12-codemap.py --check [REPO]   exit 1 if the map is missing or out of date

REPO defaults to the current folder. The map lists folders, entry points, main modules
(with their first exported names) and where each kind of file lives. It is a map, not a
copy of the code: it names files and never copies their contents.

The output has no date in it, so running it again on unchanged code changes nothing.
A hand-written section between the NOTES markers survives every refresh.

It reads file names from `git ls-files` (tracked and untracked, not ignored) when REPO is
a git checkout, and walks the folder otherwise. It writes only docs/CODEMAP.md, and
refuses when docs/ or the map is a symlink. Exit codes: 0 done or current, 1 out of date
(--check), 2 refused.
"""
import os
import re
import subprocess
import sys

MAP = os.path.join("docs", "CODEMAP.md")
NOTES_START = "<!-- codemap:notes:start -->"
NOTES_END = "<!-- codemap:notes:end -->"
DEFAULT_NOTES = "Add notes by hand here: anything a newcomer should know that the lists above do not show.\nThis section is kept when the map is refreshed."

SKIP_DIRS = {".git", "node_modules", "dist", "build", "coverage", ".next", ".turbo",
             ".cache", "vendor", "__pycache__", ".venv", "venv", "out", ".vercel"}
CODE_EXT = {".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".mts", ".cts", ".py", ".go",
            ".rs", ".rb", ".java", ".kt", ".swift", ".sql", ".sh"}
EXPORT_EXT = {".ts", ".tsx", ".js", ".jsx", ".mjs", ".mts"}
ENTRY_NAMES = {"index", "main", "server", "app", "cli", "worker", "handler"}
NEXT_ENTRY = {"page", "layout", "route", "middleware"}

# Folder names a newcomer can read at a glance. Used only as a hint after the name.
FOLDER_HINTS = {
    "src": "source code", "app": "app routes and screens", "pages": "page routes",
    "components": "UI components", "lib": "shared code", "utils": "small helpers",
    "hooks": "hooks", "api": "API handlers", "server": "server code", "db": "database",
    "migrations": "database migrations", "prisma": "database schema", "schema": "schemas",
    "types": "shared types", "tests": "tests", "test": "tests", "__tests__": "tests",
    "e2e": "end-to-end tests", "scripts": "scripts", "docs": "documentation",
    "public": "static files", "assets": "static files", "styles": "styles",
    "config": "configuration", ".github": "GitHub settings and CI", "workflows": "CI workflows",
    "handoffs": "handoff notes", "skills": "agent skills", "bin": "command-line entry points",
}

# Where each kind of thing lives: a label and a test on the repo-relative path.
KINDS = [
    ("Tests", lambda p: re.search(r"(^|/)(tests?|__tests__|e2e)/|\.(test|spec)\.[a-z]+$", p)),
    ("UI components", lambda p: re.search(r"(^|/)components/", p) or p.endswith(".tsx") and "/app/" not in "/" + p),
    ("Routes and screens", lambda p: re.search(r"(^|/)(app|pages)/.*\.(tsx|jsx|ts|js)$", p)),
    ("API handlers", lambda p: re.search(r"(^|/)api/|(^|/)route\.(ts|js)$", p)),
    ("Database", lambda p: re.search(r"(^|/)(migrations|prisma|db)/|\.sql$", p)),
    ("Shared code", lambda p: re.search(r"(^|/)(lib|utils|shared|common)/", p)),
    ("Scripts", lambda p: re.search(r"(^|/)(scripts|bin)/", p) or p.endswith(".sh")),
    ("CI", lambda p: p.startswith(".github/workflows/")),
    ("Configuration", lambda p: "/" not in p and re.search(r"(\.config\.[a-z]+|^tsconfig.*\.json|^package\.json|\.toml|\.ya?ml)$", p)),
    ("Documentation", lambda p: p.endswith(".md") and p != MAP),
]

MAX_MODULES = 40
MAX_EXPORTS = 5
MAX_FOLDERS = 40
MAX_PLACES = 6

EXPORT_RE = re.compile(
    r"^export\s+(?:default\s+)?(?:declare\s+)?(?:async\s+)?"
    r"(?:function\*?|const|let|var|class|interface|type|enum|abstract\s+class)\s+([A-Za-z_$][\w$]*)",
    re.M)


def refuse(msg):
    sys.stderr.write("REFUSED: " + msg + "\n")
    sys.exit(2)


def safe_name(p):
    # A file name with a control character or a backtick could break the Markdown.
    return not any(ord(c) < 32 or c == "`" for c in p)


def list_files(repo):
    try:
        out = subprocess.run(
            ["git", "-C", repo, "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
            capture_output=True, check=True).stdout
        files = [f for f in out.decode("utf-8", "replace").split("\0") if f]
    except (subprocess.CalledProcessError, FileNotFoundError):
        files = []
        for root, dirs, names in os.walk(repo):
            dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
            for n in names:
                files.append(os.path.relpath(os.path.join(root, n), repo).replace(os.sep, "/"))
    keep = []
    for f in files:
        parts = f.split("/")
        if any(x in SKIP_DIRS for x in parts[:-1]) or f == MAP or not safe_name(f):
            continue
        if os.path.isfile(os.path.join(repo, f)):
            keep.append(f)
    return sorted(set(keep))


def ext(p):
    return os.path.splitext(p)[1].lower()


def stem(p):
    return os.path.splitext(os.path.basename(p))[0].lower()


def read_text(repo, p, limit=200_000):
    try:
        with open(os.path.join(repo, p), "rb") as fh:
            return fh.read(limit).decode("utf-8", "replace")
    except OSError:
        return ""


def folders_section(files):
    counts = {}
    for f in files:
        parts = f.split("/")
        for depth in (1, 2):
            if len(parts) > depth:
                key = "/".join(parts[:depth])
                counts[key] = counts.get(key, 0) + 1
    keys = sorted(counts)
    lines = []
    for k in keys[:MAX_FOLDERS]:
        hint = FOLDER_HINTS.get(k.split("/")[-1])
        indent = "  " if "/" in k else ""
        lines.append("%s- `%s/` (%d file%s)%s" % (indent, k, counts[k], "" if counts[k] == 1 else "s",
                                                 ": " + hint if hint else ""))
    if len(keys) > MAX_FOLDERS:
        lines.append("- ... and %d more folders" % (len(keys) - MAX_FOLDERS))
    top_files = [f for f in files if "/" not in f]
    if top_files:
        lines.append("- Top-level files: " + ", ".join("`%s`" % f for f in top_files[:20])
                     + (" ..." if len(top_files) > 20 else ""))
    return lines or ["- (no folders)"]


def package_json(repo, files):
    import json
    out = []
    for f in files:
        if os.path.basename(f) != "package.json" or f.count("/") > 2:
            continue
        try:
            data = json.loads(read_text(repo, f))
        except ValueError:
            continue
        if not isinstance(data, dict):
            continue
        for key in ("main", "module", "types"):
            if isinstance(data.get(key), str):
                out.append("`%s` %s: `%s`" % (f, key, data[key]))
        b = data.get("bin")
        if isinstance(b, str):
            out.append("`%s` bin: `%s`" % (f, b))
        elif isinstance(b, dict):
            for name, target in sorted(b.items()):
                out.append("`%s` bin `%s`: `%s`" % (f, name, target))
        scripts = data.get("scripts")
        if isinstance(scripts, dict):
            names = [s for s in ("dev", "start", "build", "test", "check") if s in scripts]
            if names:
                out.append("`%s` scripts: %s" % (f, ", ".join("`npm run %s`" % s for s in names)))
    return out


def entry_points(repo, files):
    lines = package_json(repo, files)
    for f in files:
        depth = f.count("/")
        e, s = ext(f), stem(f)
        if e in CODE_EXT and s in ENTRY_NAMES and depth <= 2:
            lines.append("`%s`" % f)
        elif e in CODE_EXT and s in NEXT_ENTRY and re.search(r"(^|/)app/", f) and depth <= 3:
            lines.append("`%s`" % f)
        elif f.startswith(".github/workflows/") and e in (".yml", ".yaml"):
            lines.append("`%s` (CI)" % f)
        elif os.path.basename(f) in ("Dockerfile", "docker-compose.yml", "wrangler.toml", "vercel.json"):
            lines.append("`%s`" % f)
    routes = [f for f in files if re.search(r"(^|/)app/", f) and stem(f) in NEXT_ENTRY and f.count("/") > 3]
    if routes:
        lines.append("%d more route files under `app/` folders (search for `page.` or `route.`)" % len(routes))
    return ["- " + l for l in lines] or ["- (none found)"]


def modules(repo, files):
    code = [f for f in files if ext(f) in CODE_EXT and not re.search(r"\.(test|spec)\.", f)
            and not re.search(r"(^|/)(tests?|__tests__|e2e)/", f)]
    # Main modules: code in the usual source folders first, then the rest.
    def rank(f):
        return (0 if re.match(r"(src|app|lib|server|packages)/", f) else 1, f)
    code.sort(key=rank)
    lines = []
    for f in code[:MAX_MODULES]:
        names = []
        if ext(f) in EXPORT_EXT:
            for n in EXPORT_RE.findall(read_text(repo, f)):
                if n not in names:
                    names.append(n)
        shown = ", ".join("`%s`" % n for n in names[:MAX_EXPORTS])
        more = " +%d" % (len(names) - MAX_EXPORTS) if len(names) > MAX_EXPORTS else ""
        lines.append("- `%s`%s" % (f, ": " + shown + more if shown else ""))
    if len(code) > MAX_MODULES:
        lines.append("- ... and %d more code files" % (len(code) - MAX_MODULES))
    return lines or ["- (no code files)"]


def places(files):
    lines = []
    for label, test in KINDS:
        hits = [f for f in files if test(f)]
        if not hits:
            continue
        dirs = {}
        for f in hits:
            d = os.path.dirname(f) or "."
            dirs[d] = dirs.get(d, 0) + 1
        top = sorted(dirs, key=lambda d: (-dirs[d], d))[:MAX_PLACES]
        shown = ", ".join("`%s/`" % d if d != "." else "the top folder" for d in top)
        more = " and %d more" % (len(dirs) - MAX_PLACES) if len(dirs) > MAX_PLACES else ""
        lines.append("- **%s:** %s%s" % (label, shown, more))
    return lines or ["- (nothing found)"]


def old_notes(text):
    if NOTES_START in text and NOTES_END in text:
        inner = text.split(NOTES_START, 1)[1].split(NOTES_END, 1)[0]
        return inner.strip("\n")
    return DEFAULT_NOTES


def render(repo, files, notes):
    out = [
        "# Code map",
        "",
        "A short map of this repo, written by the codebase-overview skill. Read it first, then",
        "open only the files the task needs. Refresh it after changing folders, entry points",
        "or exports: `python3 -I <kit>/skills/codebase-overview/2026-12-12-codemap.py .`",
        "Everything above the notes is generated: edit only the notes.",
        "",
        "%d files mapped." % len(files),
        "",
        "## Folders",
        "",
    ]
    out += folders_section(files)
    out += ["", "## Entry points", ""] + entry_points(repo, files)
    out += ["", "## Main modules", "", "Code files and their first exported names."
            " Use the code-navigation tools (go to definition, find references) from here.", ""]
    out += modules(repo, files)
    out += ["", "## Where each kind of thing lives", ""] + places(files)
    out += ["", "## Notes", "", NOTES_START, notes, NOTES_END, ""]
    return "\n".join(out)


def main(argv):
    check = False
    args = []
    for a in argv:
        if a == "--check":
            check = True
        elif a in ("-h", "--help"):
            print(__doc__)
            return 0
        elif a.startswith("-"):
            refuse("unknown option " + a)
        else:
            args.append(a)
    if len(args) > 1:
        refuse("give at most one repo folder")
    repo = os.path.abspath(args[0] if args else ".")
    if not os.path.isdir(repo):
        refuse("not a folder: " + repo)
    docs = os.path.join(repo, "docs")
    target = os.path.join(repo, MAP)
    for p in (docs, target, target + ".tmp"):
        if os.path.islink(p):
            refuse(p + " is a symlink; the map is written only inside the repo")
    current = read_text(repo, MAP) if os.path.isfile(target) else ""
    text = render(repo, list_files(repo), old_notes(current))
    if check:
        if current == text:
            print("docs/CODEMAP.md is current")
            return 0
        print("docs/CODEMAP.md is %s: run the helper again" % ("out of date" if current else "missing"))
        return 1
    if current == text:
        print("docs/CODEMAP.md is already current")
        return 0
    os.makedirs(docs, exist_ok=True)
    tmp = target + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(text)
    os.replace(tmp, target)
    print("wrote docs/CODEMAP.md")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
