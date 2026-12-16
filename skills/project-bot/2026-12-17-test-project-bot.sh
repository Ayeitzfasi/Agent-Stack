#!/bin/bash
# The checks workflow discovers dated scripts. Keep the same entry point for local runs.
exec bash "$(dirname "$0")/test-project-bot.sh"
