#!/bin/bash
# KIT-679. Offline comparison fixture and independent real handler probe.
# No Codex process, trust store, installed plugin or live worker involved.
set -eu
cd "$(dirname "$0")/../.."
exec python3 -I - <<'PY'
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

passed = 0


def fail_closed(kind, error, traceback):
    # Even fixture setup errors can contain an absolute workspace path.
    print("WRONG | isolated Stop test failed (" + kind.__name__ + ")", file=sys.stderr)


sys.excepthook = fail_closed


def check(label, condition):
    global passed
    if not condition:
        raise SystemExit("WRONG | " + label)
    print("OK |", label)
    passed += 1


def bundle(root):
    """rust-v0.178.0 plugin_fingerprint.rs for tiny, static Unix fixture trees."""
    digest = hashlib.sha256(b"codex-plugin-bundle-v1")

    def field(data):
        digest.update(len(data).to_bytes(8, "little"))
        digest.update(data)

    def visit(path):
        if path != root and (path.name in {"__pycache__", ".venv"}
                             or path.name.endswith((".pyc", ".egg-info"))):
            return
        if path.is_symlink():
            raise ValueError("unexpected fixture link")
        field(b"" if path == root else os.fsencode(path.relative_to(root)))
        if path.is_dir():
            digest.update(b"directory")
            for child in sorted(path.iterdir(), key=lambda p: os.fsencode(p.name)):
                visit(child)
        elif path.is_file():
            digest.update(b"file")
            field(path.read_bytes())
        else:
            raise ValueError("unexpected fixture entry")

    visit(root)
    return digest.hexdigest()


def stop_declaration(root):
    # Compare the parsed declaration directly. No emulation of TOML normalization.
    events = json.loads((root / "hooks/hooks.json").read_bytes())["hooks"]
    group, = events["Stop"]
    handler, = group["hooks"]
    return handler


def matches(root, cached_declaration, snapshot):
    # Modern two-part equality only. Snapshots are values held in memory.
    declaration, content = snapshot
    return cached_declaration == declaration and bundle(root) == content


def probe_handler(root, scratch):
    # Keep the package, git metadata and witness outside the fingerprinted tree.
    repo = scratch / "project"
    tools = scratch / "bin"
    repo.mkdir()
    tools.mkdir()
    for name in ("git", "cat", "jq"):
        binary = shutil.which(name, path="/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin")
        if not binary:
            raise SystemExit("Missing fixture prerequisite " + name)
        (tools / name).symlink_to(binary)
    env = dict(PATH=str(tools), HOME=str(scratch), TMPDIR=str(scratch),
               GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
               GIT_CEILING_DIRECTORIES=str(scratch), ORCA_CLI_BIN_DIR=str(tools),
               ORCA_TERMINAL_HANDLE="fixture", CLAUDE_PLUGIN_ROOT=str(root))

    def run(*args, payload=None):
        return subprocess.run(args, cwd=repo, env=env, text=True, input=payload,
                              capture_output=True, timeout=10, check=True).stdout

    def stub(path, body):
        path.write_text("#!/bin/sh\n" + body + "\n")
        path.chmod(0o700)

    run("git", "init", "-q", "-b", "fixture", "--template=")
    run("git", "-c", "user.name=fixture", "-c", "user.email=fixture@example.invalid",
        "commit", "-q", "--allow-empty", "-m", "fixture")
    run("git", "update-ref", "refs/remotes/origin/main", "HEAD")
    (repo / "package.json").write_text('{"scripts":{"dupcheck":"fixture"}}')
    stub(tools / "orca", """[ "$1 $2" = "orchestration worker-list" ] || exit 9
echo '{"ok":true,"result":{"workers":[{"terminal":"fixture","terminalState":"running"}]}}'""")
    stub(tools / "node", "exit 9")
    checker = repo / "node_modules/.bin/jscpd"
    checker.parent.mkdir(parents=True)
    stub(checker, "exit 9")
    stub(tools / "npm", """[ "$*" = "run --silent dupcheck" ] || exit 9
echo invoked >> witness
if [ -f reject ]; then echo fixture-rejected; exit 7; fi""")

    # Fixed executable, never evaluate manifest text. See hooks/src/events/stop.rs.
    payload = dict(session_id="fixture", turn_id="one", hook_event_name="Stop",
                   cwd=str(repo), model="fixture", transcript_path=None,
                   permission_mode="default", last_assistant_message="done",
                   stop_hook_active=False)
    witness = repo / "witness"

    def invoke():
        return run(str(root / script), payload=json.dumps(payload))

    check("real Stop reaches the check exactly once and allows completion",
          invoke() == "" and witness.read_text() == "invoked\n")
    (repo / "reject").touch()
    refusal = json.loads(invoke())
    check("real Stop returns the fixture failure as a block",
          refusal["decision"] == "block" and "fixture-rejected" in refusal["reason"]
          and witness.read_text() == "invoked\n" * 2)
    payload["stop_hook_active"] = True
    check("a retry is silent without invoking the check again",
          invoke() == "" and witness.read_text() == "invoked\n" * 2)


script = "hooks/2026-12-12-dupcheck-stop.sh"
with tempfile.TemporaryDirectory(prefix=".stop-test-", dir=Path.cwd()) as work:
    scratch = Path(work)
    root = scratch / "bundle"
    root.mkdir()
    guide = root / "a"
    guide.write_bytes(b"A")
    # Independent vector for root + one file, from the framed byte stream.
    check("v1 directory and file framing", bundle(root) ==
          "beef8f71c86aa7806ee19ec068f6965e0132c3006013744b33be3d6b922081a4")
    for name in (".claude-plugin/plugin.json", "hooks/hooks.json", script):
        (root / name).parent.mkdir(exist_ok=True)
        shutil.copy(name, root / name)
    declaration = stop_declaration(root)
    check("manifest selects the executable under test",
          declaration["type"] == "command" and declaration["command"] ==
          '"${CLAUDE_PLUGIN_ROOT}/' + script + '"' and os.access(root / script, os.X_OK))
    old = (declaration, bundle(root))
    check("unchanged bundle matches", matches(root, declaration, old))
    (root / "generated.pyc").touch()
    check("excluded bytecode does not invalidate the snapshot", matches(root, declaration, old))
    guide.write_bytes(b"B")
    fresh = (stop_declaration(root), bundle(root))
    check("same-size edit outside hooks changes only content",
          old[0] == fresh[0] and old[1] != fresh[1])
    check("same files fail the stale snapshot and match the fresh one",
          not matches(root, declaration, old) and matches(root, declaration, fresh))
    check("a stale declaration alone also fails",
          not matches(root, dict(declaration, timeout=999), fresh))
    probe_handler(root, scratch)
    check("handler work leaves the bundle unchanged", matches(root, declaration, fresh))
    guide.write_bytes(b"A")
    check("restoring bytes reverses the comparison",
          matches(root, declaration, old) and not matches(root, declaration, fresh))
    metadata = root / ".git"
    metadata.mkdir()
    (metadata / "index").write_bytes(b"fixture")
    check("Git metadata counts if present", not matches(root, declaration, old))

print(f"{passed} passed, 0 wrong (fixture and kit handler, no Codex event)")
PY
