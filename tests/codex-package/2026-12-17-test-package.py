"""KIT-680. Synthetic marketplace and cache, real setup backup and update comparison."""
import json
import os
from unittest.mock import patch
from pathlib import Path
import re
import runpy
import shutil
import sys
import tempfile
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
build = SimpleNamespace(**runpy.run_path(str(HERE / "2026-12-17-build-package.py")))
runtime = SimpleNamespace(**runpy.run_path(str(HERE / "2026-12-17-inventory.py")))
update = SimpleNamespace(**runpy.run_path(str(build.REPO / "skills/setup-mac/2026-12-15-update-kit.py")))
PLUGIN = "zeroe-agentic@zeroe"
FOUR = ["sessionEnd", "sessionStart", "sessionStart", "stop"]
SCHEMA = "https://agent-plugins.org/schemas/1.0.0/plugin.schema.json"
passed = 0


def check(label, condition):
    global passed
    if not condition:
        raise SystemExit("WRONG | " + label)
    print("ok | " + label)
    passed += 1


def read(path):
    return json.loads(path.read_bytes())


def simulate(root):
    """Only the fixture shapes, matching rust-v0.178.0 loader.rs and manifest.rs."""
    if (root / "plugin.json").exists():
        assert read(root / "plugin.json")["$schema"] == SCHEMA
        return []
    manifest = root / build.MANIFEST
    value = read(manifest).get("hooks") if manifest.exists() else None
    default = root / build.DEFAULT
    if value is None or value == []:
        value = read(default) if default.exists() else {"hooks": {}}
    return [event[0].lower() + event[1:] for event, groups in value["hooks"].items()
            for group in groups for command in group["hooks"] if command["type"] == "command"]


def run(root, real):
    home = root / "account"
    home.mkdir()
    market = root / "source"
    store = home / update.setup.CODEX_STORE_PATHS[1]
    cache = store / "local"
    config = home / "config.toml"
    config.write_text('project_doc_fallback_filenames = ["CLAUDE.md"]\ncli_auth_credentials_store = "file"\n[marketplaces.zeroe]\n'
                      'source_type = "local"\nsource = ' + json.dumps(str(market)) +
                      '\n[plugins."' + PLUGIN + '"]\nenabled = true\n')
    host = home / "hooks.json"
    host.write_text('{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"true"}]}]}}')
    managed = root / "policy"
    managed.mkdir()
    (managed / "requirements.toml").write_text('[[hooks.PreToolUse]]\n'
                                              '[[hooks.PreToolUse.hooks]]\ntype="command"\ncommand="true"\n')
    policy_digest = update.digest(managed)
    original = config.read_bytes(), host.read_bytes()
    inventory = runtime.Inventory(root, home, update.usage["codex_app_server"]) if real else None
    claude = root / "claude"
    build.snapshot(claude)
    (claude / build.MANIFEST).unlink()
    (claude / build.MANIFEST).parent.rmdir()
    baseline = update.digest(claude)
    shared = build.build_candidate(root / "shared", separate=False)
    candidate = build.build_candidate(root / "separate")
    entries = list((claude / "skills").glob("*/SKILL.md"))
    assert len(entries) == 26 and all(("name: " + p.parent.name) in p.read_text().splitlines() for p in entries)
    paths = {"zeroe-agentic:" + p.parent.name: cache / p.relative_to(claude) for p in entries}
    links = [candidate / p.parent.relative_to(claude) / link for p in entries
             for link in re.findall(r"\]\((\.[^#)]+)", p.read_text())]
    check("single source for skills, scripts, templates, rules and reviewer resources",
          all(update.digest(claude / d) == update.digest(candidate / d)
              for d in ("skills", "templates", "docs", "bots", "agents", "schema"))
          and links and all(candidate in p.resolve().parents and p.exists() for p in links)
          and (candidate / "hooks/2026-12-06-hook-check.sh").stat().st_mode & 0o111
          and (candidate / "skills/secure-build/../../docs/2026-12-13-security-control-map.md").is_file()
          and not (candidate / build.DEFAULT).exists())
    try:
        build.build_candidate(candidate)
    except FileExistsError:
        check("builder refuses to overlay an existing destination", True)
    else:
        raise AssertionError()

    def select(source):
        if market.exists():
            shutil.rmtree(market)
        shutil.copytree(source, market)

    def replace():
        # Model a full store replacement, including obsolete versions, only in scratch.
        if store.exists():
            shutil.rmtree(store)
        shutil.copytree(market, cache)

    def events():
        listing = read(cache / ".claude-plugin/marketplace.json")
        item, = listing["plugins"]
        assert item["source"] == "./" and item["name"] + "@" + listing["name"] == PLUGIN
        assert read(cache / ".claude-plugin/plugin.json")["name"] == item["name"]
        if (cache / build.MANIFEST).exists():
            manifest = read(cache / build.MANIFEST)
            assert manifest["name"] == item["name"] and manifest["skills"] == "./skills/"
        assert all(p.is_file() for p in paths.values())
        assert original == (config.read_bytes(), host.read_bytes())
        assert update.digest(managed) == policy_digest
        if inventory:
            return sorted(inventory.read(PLUGIN, paths))
        return sorted(simulate(cache))

    def clean():
        kit = update.codex_kit(home)
        return (events() == [] and kit.root == cache and not update.compare(kit, {}).different
                and (cache / build.DEFAULT).exists() and list(store.iterdir()) == [cache])

    select(claude)
    replace()
    check("failing control: legacy package registers four and fails zero", events() == FOUR)
    manifest = cache / build.MANIFEST
    manifest.parent.mkdir()
    metadata = read(shared / build.MANIFEST)
    for label, value, expected in [
        ("compatibility omission discovers four", {}, FOUR),
        ("empty array falls back to four", {"hooks": []}, FOUR),
        ("explicit empty hook map wins over default file", {"hooks": {"hooks": {}}}, []),
    ]:
        manifest.write_text(json.dumps({"name": "zeroe-agentic", "skills": "./skills/", **value}))
        check(label, events() == expected)
    replace()
    (cache / "plugin.json").write_text(json.dumps({"$schema": SCHEMA, "name": "zeroe-agentic",
                                                   "version": "1.0.0", "description": "Fixture"}))
    check("portable root omission with legacy file on 0.178.0", events() == [])
    select(shared)
    if inventory:
        # Exercise the production transaction with read-only confined discovery.
        # Only the copy operation and process list are simulated.
        setup = update.setup
        transaction = setup.codex_install_transaction

        def plugin(binary, account, cwd, *args):
            assert account == home and cwd == inventory.cwd
            if args == ("add", PLUGIN):
                assert not store.exists()
                shutil.copytree(market, cache)
                return {}
            assert args in (("marketplace", "list"), ("list", "--marketplace", "zeroe"))
            return json.loads(inventory.command("plugin", *args, "--json"))

        def rpc(*calls):
            assert all(c["method"] in ("config/read", "hooks/list", "skills/list") for c in calls)
            return inventory.rpc(str(inventory.launch), str(inventory.cwd), str(home), *calls)

        preview = update.compare(update.codex_kit(home), {})
        stores = [(home / setup.CODEX_STORE_PATHS[0], inventory.cwd), (store, inventory.cwd)]
        with patch.dict(os.environ, inventory.env, clear=True), patch.dict(
                transaction.__globals__, codex_plugin_command=plugin, codex_busy=lambda: False):
            transaction(None, home, inventory.cwd, None, {}, rpc, stores, verify=lambda: update.verify(preview))
        check("confined inventory passes the shared transaction after legacy replacement", clean())
    else:
        replace()
    check("committed shipping tree keeps Claude files and returns zero",
          events() == [] and update.digest(cache / "hooks") == update.digest(claude / "hooks")
          and update.digest(cache / ".claude-plugin") == update.digest(claude / ".claude-plugin"))
    select(candidate)
    shutil.rmtree(store)
    replace()
    check("fresh separate package returns zero with %d skills" % len(paths),
          events() == [] and update.digest(market) == update.digest(cache))
    select(shared)
    replace()
    check("same local version refresh returns zero", clean())
    select(claude)
    replace()
    (store / "obsolete").mkdir()
    (cache / "stale").write_text("old")
    select(shared)
    shutil.copytree(market, cache, dirs_exist_ok=True)
    check("overlay rejected despite zero because old files remain", events() == [] and not clean())
    replace()
    check("upgrade replaces residue and old version while keeping Claude definitions", clean())
    guide = market / "README.md"
    guide.write_bytes(guide.read_bytes() + b"\nFixture edit\n")
    check("updater detects unrelated content change", update.compare(update.codex_kit(home), {}).different)
    replace()
    check("unrelated change reached cache with zero hooks", clean())
    select(claude)
    replace()
    previous = update.digest(store)
    select(shared)
    preview = update.compare(update.codex_kit(home), {})
    try:
        with update.setup.kit_backup([(store, root)], [config], root):
            replace()
            update.verify(preview)
            metadata["hooks"] = read(claude / build.DEFAULT)
            manifest.write_text(json.dumps(metadata))
            check("injected registration detected with all four events", events() == FOUR)
            with config.open("a") as output:
                output.write("# changed during refresh\n")
            update.verify(preview)
    except update.Refused:
        check("real backup restores previous bytes, config and four events",
              previous == update.digest(store) and events() == FOUR)
    else:
        raise AssertionError("updater accepted a changed tree")
    check("Claude bundle, original hook definitions and unrelated policy unchanged",
          update.digest(claude) == baseline and update.digest(managed) == policy_digest
          and all((claude / p).read_bytes() == (build.REPO / p).read_bytes()
                  for p in (build.DEFAULT, ".claude-plugin/plugin.json", ".claude-plugin/marketplace.json")))


if __name__ == "__main__":
    if sys.argv[1:] not in ([], ["--simulate"], ["--require-runtime"]):
        raise SystemExit("Use --simulate or --require-runtime.")
    real = runtime.AVAILABLE and "--simulate" not in sys.argv
    if not real and "--require-runtime" in sys.argv:
        raise SystemExit("Codex 0.178.0 on macOS required.")
    print("Real Codex 0.178.0 inventory" if real else "SIMULATION ONLY | no runtime inventory")
    print("Synthetic cache transitions and managed policy. No installation or turn.")
    try:
        with tempfile.TemporaryDirectory(dir="/private/tmp" if real else None) as temp:
            run(Path(temp).resolve(), real)
    except Exception as exc:
        # Even assertion tracebacks or CLI diagnostics could expose account paths.
        import traceback
        lines = [str(f.lineno) for f in traceback.extract_tb(exc.__traceback__) if Path(f.filename).parent == HERE]
        raise SystemExit("WRONG | %s at test lines %s" % (type(exc).__name__, ", ".join(lines))) from None
    print("%d passed, 0 wrong" % passed)
