#!/usr/bin/env python3
"""Compatibility for older setup and update calls. Never change bots or trust."""
import argparse
import re
import sys


def main(argv):
    p = argparse.ArgumentParser(prog="2026-12-14-bots.py", description=__doc__.split("\n")[0])
    p.add_argument("--definitions", help=argparse.SUPPRESS)
    sub = p.add_subparsers(dest="cmd")
    sp = sub.add_parser("plan")
    sp.add_argument("--project")
    sp.add_argument("--agent", choices=("codex", "claude"))
    si = sub.add_parser("install")
    scope = si.add_mutually_exclusive_group()
    scope.add_argument("--project")
    scope.add_argument("--shared", action="store_true")
    si.add_argument("--dry-run", action="store_true")
    st = sub.add_parser("trust")
    st.add_argument("--project")
    st.add_argument("--dry-run", action="store_true")
    for s in (sp, si, st):
        s.add_argument("--definitions", default=argparse.SUPPRESS)
    args = p.parse_args(argv)
    if not args.cmd:
        p.print_help()
        return 2
    if args.project is not None and not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", args.project):
        p.error("Expected --project owner/name")
    # Older updaters invoke install --shared from the newly downloaded kit.
    print("Bots and trust unchanged. No shared bots required. "
          "For a requested project manager, use /project-bot in private Home if installed.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
