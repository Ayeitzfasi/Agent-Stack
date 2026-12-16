#!/bin/bash
# This name is the task's entry point. The coordinate suite also runs it in CI.
set -eu
here=$(cd "$(dirname "$0")" && pwd -P)
world=$(mktemp -d "${TMPDIR:-/tmp}/home-loop.XXXXXX")
trap 'rm -rf "$world"' EXIT
world=$(cd "$world" && pwd -P)
log=$(bash "$here/2026-12-06-test-coordinate.sh" --setup-only "$world" 2>&1) || { echo "$log"; exit 1; }
. "$world/env.sh"
export ORCA_CLI_COMMAND="$world/bin/orca"
export HOME="$world" PYTHONDONTWRITEBYTECODE=1
cd "$world"
python3 -I "$here/2026-12-17-test-home-chat.py"
