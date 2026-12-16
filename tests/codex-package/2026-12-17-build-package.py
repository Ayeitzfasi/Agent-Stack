"""Build fresh trees in a caller's private scratch directory. No install commands."""
import io
import json
from pathlib import Path
import shutil
import subprocess
import tarfile

REPO = Path(__file__).resolve().parents[2]
DEFAULT = "hooks/hooks.json"
MANIFEST = ".codex-plugin/plugin.json"


def snapshot(destination):
    """Export committed resources only. Reject links, special files and path escapes."""
    destination.mkdir(mode=0o700)
    data = subprocess.check_output(
        ["git", "archive", "--format=tar", "HEAD", "--", ".claude-plugin", "skills",
         "agents", "bots", "templates", "schema", "hooks", "docs", "plugins",
         "README.md", "CLAUDE.md", "AGENTS.md", "KIT-CONTRACT.md", "KIT_OPEN_ITEMS.md",
         "KIT_VARIANCE_LOG.md"],
        cwd=REPO, stderr=subprocess.DEVNULL, env={"PATH": "/usr/bin:/bin", "GIT_NO_LAZY_FETCH": "1"})
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        for entry in archive:
            name = Path(entry.name)
            if name.is_absolute() or ".." in name.parts:
                raise ValueError("invalid archive path")
            if entry.isdir():
                continue
            if not entry.isfile():
                raise ValueError("expected regular files")
            path = destination / name
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open("xb") as output:
                shutil.copyfileobj(archive.extractfile(entry), output)
            path.chmod(0o755 if entry.mode & 0o111 else 0o644)


def build_candidate(destination, *, separate=True):
    """Use a Codex declaration and optionally omit the legacy discovery file too."""
    snapshot(destination)
    manifest = json.loads((destination / ".claude-plugin/plugin.json").read_bytes())
    if manifest["name"] != "zeroe-agentic" or set(manifest) != {"name", "description", "author"}:
        raise ValueError("review changed plugin metadata")
    manifest.update(skills="./skills/", hooks={"hooks": {}})
    path = destination / MANIFEST
    path.parent.mkdir()
    with path.open("x", encoding="utf-8") as output:
        json.dump(manifest, output, indent=2)
    if separate:
        # Only the fresh snapshot. Keep helper scripts that skills address by path.
        (destination / DEFAULT).unlink()
    return destination
