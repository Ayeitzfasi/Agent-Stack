"""Minimal local marketplace shared by the two simulated CLI suites."""
from pathlib import Path
import shutil


def populate(root):
    kit = Path(__file__).resolve().parents[2]
    for name in (".codex-plugin/plugin.json", ".claude-plugin/plugin.json",
                 ".claude-plugin/marketplace.json", "hooks/hooks.json"):
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(kit / name, path)
    for skill in (kit / "skills").glob("*/SKILL.md"):
        path = root / skill.relative_to(kit)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("fixture")
