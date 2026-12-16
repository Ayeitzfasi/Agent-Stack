#!/bin/bash
# Keep discovery independent of the calling account and its working directory.
set -eu
cd "$(dirname "$0")"
exec python3 -I -B 2026-12-17-test-package.py "$@"
