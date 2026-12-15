#!/bin/bash
# Record the review's browser evidence status for QA and design (KIT-189, decision 101).
# A Codex browser walk needs an isolated profile and app-only access before it can run here.
#
#   browser-evidence.sh --checkout <dir> --criteria <file> --screens <file> --out <dir> [--url <app url>]
#
# The result is always browser/summary.md after valid arguments. Exit 0 for a diff with no screens,
# 1 for unavailable browser evidence and 2 for invalid arguments.

checkout=""; criteria=""; screens=""; out=""; url=""
while [ $# -gt 0 ]; do
  case "$1" in
    --checkout|--criteria|--screens|--out|--url)
      [ $# -ge 2 ] || { echo "browser-evidence: $1 needs a value" >&2; exit 2; }
      case "$1" in
        --checkout) checkout=$2 ;; --criteria) criteria=$2 ;; --screens) screens=$2 ;;
        --out) out=$2 ;; --url) url=$2 ;;
      esac
      shift 2 ;;
    *) echo "browser-evidence: unknown argument $1" >&2; exit 2 ;;
  esac
done
[ -n "$checkout" ] && [ -n "$criteria" ] && [ -n "$out" ] || {
  echo "usage: $0 --checkout <dir> --criteria <file> --screens <file> --out <dir> [--url <app url>]" >&2; exit 2; }

B="$out/browser"
mkdir -p -m 700 "$B" || { echo "browser-evidence: cannot make $B" >&2; exit 1; }
say() { printf '%s\n' "$1" > "$B/summary.md"; echo "browser-evidence: $1" >&2; }

if [ -z "$screens" ] || [ ! -s "$screens" ]; then
  say "Browser step: skipped, the diff changes no screen."
  exit 0
fi
if [ -n "$url" ] && ! printf '%s' "$url" | LC_ALL=C grep -Eqx '(http://(localhost|127\.0\.0\.1)(:[0-9]{1,5})?|https://[A-Za-z0-9.-]+)(/[A-Za-z0-9._~/-]*)?'; then
  say "Browser step: could not run, the app address is not localhost or an https preview."
  exit 1
fi
say "Browser step: could not run, no verified Codex browser walk with an isolated profile and app-only access is available. No criteria were verified."
exit 1
