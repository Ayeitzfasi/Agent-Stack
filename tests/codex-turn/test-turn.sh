#!/bin/bash
set -eu
cd "$(dirname "$0")"
exec python3 -I -B 2026-12-17-test-turn.py
