#!/usr/bin/env bash
# Keep the public command stable. The static job calls this entry point directly.
set -euo pipefail
cd "$(dirname "$0")/../.."
exec python3 -I skills/setup-mac/2026-12-17-test-safeguards.py
