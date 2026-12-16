"""Read only plugin and cwd inventory. Never open a thread or run a hook."""
import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
from unittest.mock import patch

VERSION = "0.178.0"
BINARY = Path.home() / "Library/Application Support/orca/agent-runtimes/codex" / VERSION / "bin/codex"
AVAILABLE = sys.platform == "darwin" and BINARY.is_file()

# The specific file-read-data deny needs a matching exception for scratch.
# Permit execution of this binary alone. No network, Keychain or user files.
PROFILE = """
(version 1)
(allow default)
(deny network* file-write* process-exec)
(deny mach-lookup (global-name "com.apple.securityd") (global-name "com.apple.securityd.xpc"))
(deny file-read-data (subpath "/Users") (subpath "/private/tmp") (subpath "/private/var/folders")
      (subpath "/private/etc/codex") (subpath "/Library/Managed Preferences"))
(allow process-exec file-read* (literal (param "EXE")))
(allow file-read-data file-read* file-write* (subpath (param "TEMP")))
(allow file-write* (literal "/dev/null") (literal "/dev/zero"))
"""


class Inventory:
    def __init__(self, root, home, rpc):
        self.cwd = root / "work"
        self.cwd.mkdir()
        self.home = home
        self.rpc = rpc
        temp = root / "tmp"
        temp.mkdir()
        self.env = dict(HOME=str(root), CODEX_HOME=str(home), TMPDIR=str(temp) + "/",
                        SQLITE_TMPDIR=str(temp), PATH="/usr/bin:/bin")
        cmd = ["/usr/bin/sandbox-exec", "-D", "EXE=" + str(BINARY), "-D", "TEMP=" + str(root),
               "-p", PROFILE, str(BINARY)]
        self.launch = root / "inventory"
        self.launch.write_text('#!/bin/sh\nexec ' + shlex.join(cmd) + ' "$@"\n')
        self.launch.chmod(0o700)
        if self.command("--version").strip() != b"codex-cli 0.178.0":
            raise ValueError("unexpected runtime version")

    def command(self, *args):
        return subprocess.check_output([str(self.launch), *args], env=self.env, cwd=self.cwd,
                                       stderr=subprocess.PIPE, timeout=15)

    def read(self, plugin, skill_paths):
        installed = json.loads(self.command("plugin", "list", "--marketplace", "zeroe", "--json"))
        item, = installed["installed"]
        assert item["pluginId"] == plugin and item["enabled"] and item["installed"]
        params = {"cwds": [str(self.cwd)]}
        # Reuse the kit's bounded RPC reader. No ambient environment reaches its subprocess.
        with patch.dict(os.environ, self.env, clear=True):
            hooks, skills = self.rpc(str(self.launch), str(self.cwd), str(self.home),
                                     {"method": "hooks/list", "params": params},
                                     {"method": "skills/list", "params": params})
        row, = hooks["data"]
        catalog, = skills["data"]
        assert row["cwd"] == catalog["cwd"] == str(self.cwd)
        assert row["errors"] == row["warnings"] == catalog["errors"] == []
        found = {s["name"]: Path(s["path"]) for s in catalog["skills"]
                 if s.get("pluginId") == plugin and s["enabled"]}
        assert found == skill_paths and len(skill_paths) == sum(
            s.get("pluginId") == plugin for s in catalog["skills"])
        host, = [h for h in row["hooks"] if h.get("pluginId") != plugin]
        assert (host["source"], host["command"], host["eventName"], host["enabled"]) == (
            "user", "true", "stop", True)
        return [h["eventName"] for h in row["hooks"] if h.get("pluginId") == plugin]
