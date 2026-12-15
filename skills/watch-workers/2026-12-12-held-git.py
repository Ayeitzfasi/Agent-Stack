#!/usr/bin/env python3
"""Decide a worker's held git command for watch-workers step 4 (the plan task "Harden held git
commands in watch-workers", KIT-146; decisions 23, 29 and 32).

A git command reads the repo's config, and a worker can change that config from its workspace. So
an approved git command can run a program the worker planted: a pager, an external diff, a
textconv filter, a pre-push hook, an ssh command, a credential helper, a remote program. The
coordinator may approve only two git forms, written exactly as below, and nothing else.

  The git read (any two commits, main and prod included; never the working tree):
    git -C <workspace> --no-pager --no-lazy-fetch -c core.pager=cat -c core.fsmonitor=false diff --no-ext-diff --no-textconv --submodule=short <rev>...<rev> --
    (or <rev>..<rev>). <rev> is a plain name: letters, digits, '.', '_', '/', '-'. The closing --
    makes git take the range as revisions only, never as a file in the working tree.

  The push (the worker's own branch, never main or prod):
    git -C <workspace> -c core.hooksPath=/dev/null -c core.fsmonitor=false -c core.sshCommand=ssh -c credential.helper= -c credential.helper=osxkeychain push --no-verify --no-signed --recurse-submodules=no origin refs/heads/<own branch>:refs/heads/<own branch>

  -C <workspace> pins the folder git runs in to the one the config check reads. Without it, git
  runs in whatever repo the worker's shell is in, such as a repo it made inside its workspace
  with its own config (PR #135's review, B1). <workspace> is the absolute path the coordinator
  passes with --workspace, written exactly: plain, or in single or double quotes when it holds a
  space. Any other -C, a second -C, or none is denied.

  Every held merge or pull is denied, in every form (session 49's decision, new-oq-4).

  held-git.py classify --branch <own branch> --workspace <dir> --command-file <file>
      Reads the held command from <file>: one line, the command alone, without Claude Code's
      description line. <dir> is the same workspace path the coordinator passes to read-config
      or push-config. Prints one JSON line: form (read, push, merge, git-other or not-git),
      allowed (true or false; null for not-git), why, and instead (what to tell the worker).
      Exit 0 when allowed, 1 when denied, 3 when it is not a git command (the other points of
      step 4 decide it; a command that runs git another way, such as gh pr create or a script,
      is still not safe for that), 2 on a usage error. The form is only one of step 4's points: the
      coordinator still checks the folders, the unpushed commits and the hard rules.

  held-git.py read-config --workspace <dir>
      Before approving the read: the repo's own config, as git reads it in <dir>, must name no
      program git could run or address it could be sent to (repo_config_runs_nothing in
      skills/coordinate/2026-12-06-workspace.sh, the kit's one list), and set up no partial clone
      (extensions.partialClone, remote.<name>.promisor or partialclonefilter), whose lazy fetch
      would run a remote's transport programs. Prints one JSON line; exit 0 when safe, 1 when not.

  held-git.py push-config --workspace <dir> --repo <owner/name>
      Before approving the push: the same checks as read-config, and remote "origin" must
      have one url, https://github.com/<owner>/<name> (with or without .git), and no other key
      but fetch and gh-resolved (no pushurl, receivepack, uploadpack, vcs, push or mirror). No
      remote of any name may set receivepack, uploadpack or vcs, or have a url (or pushurl) that is
      a local path, file://, or a <transport>:: helper such as ext:: or fd::. Both config checks
      refuse include.path and includeIf.*.path outright, so no other file's keys go unread. It
      runs only `git config` reads with the file monitor and hooks off. Prints one JSON line;
      exit 0 when the config is safe, 1 when not, 2 on a usage error.

Never put the held command into a shell argument: it comes from the worker's screen. Write it to
a file with the Write tool and pass the file.
"""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
WORKSPACE_SH = HERE.parent / "coordinate" / "2026-12-06-workspace.sh"
SAFE_GIT = ["git", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"]

BRANCH_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._/-]{0,99}")
PROTECTED = {"main", "prod", "head"}
# A revision for the read: a plain name, with no ".." inside it, so "a...b" splits one way only.
REV = r"[A-Za-z0-9](?:[A-Za-z0-9_/-]|\.(?!\.))*"
RANGE_RE = re.compile(rf"({REV})(\.\.\.?)({REV})")
# The only characters either form needs. Anything else (quotes, $, `, ;, &, |, <, >, \, globs,
# a newline) could start a second command or change the words, so the command is denied.
PLAIN_RE = re.compile(r"[A-Za-z0-9 ._/=:-]*")
GIT_WORD_RE = re.compile(r"(?:^|[^A-Za-z0-9_.-])git(?:[^A-Za-z0-9_-]|$)")
MERGE_WORD_RE = re.compile(r"(?<![A-Za-z0-9_./=-])(?:merge|pull)(?![A-Za-z0-9_./-])")

READ_WORDS = ["git", "--no-pager", "--no-lazy-fetch", "-c", "core.pager=cat", "-c", "core.fsmonitor=false",
              "diff", "--no-ext-diff", "--no-textconv", "--submodule=short"]
PUSH_OPTIONS = ["-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false", "-c", "core.sshCommand=ssh",
                "-c", "credential.helper=", "-c", "credential.helper=osxkeychain"]
PUSH_FLAGS = ["--no-verify", "--no-signed", "--recurse-submodules=no"]
READ_FORM = "git -C <workspace> " + " ".join(READ_WORDS[1:]) + " <rev>...<rev> --"
PUSH_FORM = ("git -C <workspace> " + " ".join(PUSH_OPTIONS) + " push " + " ".join(PUSH_FLAGS)
             + " origin refs/heads/<own branch>:refs/heads/<own branch>")
PROMISOR_KEYS = r"^(extensions\.partialclone|remote\..*\.promisor|remote\..*\.partialclonefilter)$"
# include.path and includeIf.<condition>.path pull in another file; refused outright (B1 fix round).
INCLUDE_KEYS = r"^(include\.path|includeif\..*\.path)$"
# Keys of any remote that run a program or pick a helper, and every remote's urls.
REMOTE_RUN_KEYS = r"^remote\..*\.(receivepack|uploadpack|vcs|url|pushurl)$"
NETWORK_URL_RE = re.compile(r"(?:https?|ssh|git)://[^\s]+|[A-Za-z0-9._-]+@[A-Za-z0-9.-]+:[^\s]+")
REMOTE_KEYS_ALLOWED = {"remote.origin.url", "remote.origin.fetch", "remote.origin.gh-resolved"}
# A workspace git may be pinned to: absolute, plain characters (a space allowed), no empty, "." or
# ".." part, no trailing slash. No ~, variable, glob or quote can be in it.
WORKSPACE_RE = re.compile(r"(?:/[A-Za-z0-9 _.-]+)+")


def out(obj, code):
    print(json.dumps(obj))
    return code


def usage(msg):
    print(f"held-git: {msg}", file=sys.stderr)
    return 2


def branch_ok(b):
    return (bool(BRANCH_RE.fullmatch(b)) and ".." not in b and "//" not in b
            and not b.endswith(("/", ".", ".lock")) and not b.lower().startswith("refs/"))


def workspace_ok(w):
    parts = w.split("/")[1:]
    return (bool(WORKSPACE_RE.fullmatch(w)) and all(p not in (".", "..") and p == p.strip() for p in parts))


def unpin(cmd, workspace):
    """The command after `git -C <workspace> `, written plain or in single or double quotes, when
    it starts that way with exactly this workspace; otherwise None."""
    head = "git -C "
    if not cmd.startswith(head):
        return None
    rest = cmd[len(head):]
    spellings = [f"'{workspace}' ", f'"{workspace}" ']
    if " " not in workspace:
        spellings.append(workspace + " ")
    for sp in spellings:
        if rest.startswith(sp):
            return rest[len(sp):]
    return None


def verdict(form, allowed, why, instead=""):
    code = 3 if allowed is None else (0 if allowed else 1)
    return out({"form": form, "allowed": allowed, "why": why, "instead": instead}, code)


def classify(branch, workspace, text):
    lines = [ln for ln in text.splitlines() if ln.strip()]
    if not lines:
        return verdict("git-other", False, "the command file is empty",
                       "write the held command alone, on one line, to a file and run again")
    cmd = lines[0].strip()
    # Quotes and backslashes are dropped first, so g\it or gi''t still reads as git; $(printf git)
    # holds the word itself. Exit 3 does not make a command safe (SKILL.md step 4).
    is_git = any(GIT_WORD_RE.search(re.sub(r"[\"'\\\\]", "", ln)) for ln in lines)
    if not is_git:
        return verdict("not-git", None, "not a git command: decide it by the other points of step 4")
    if len(lines) > 1:
        return verdict("git-other", False,
                       "the command has more than one line, and a second line can be a second command",
                       "if the last line is Claude Code's description or the line was wrapped, write the "
                       "command alone on one line to a file with the Write tool and run again; otherwise deny")
    rest = unpin(cmd, workspace)
    # After the pin only, so a workspace path with a word such as "pull" in it is not read as one.
    if MERGE_WORD_RE.search(cmd if rest is None else rest):
        return verdict("merge", False,
                       "a held git merge or git pull is never approved, in any form (decisions 23 and 36)",
                       "do not merge: work on your own branch and stop at your pull request")
    if rest is None:
        words = cmd.split()
        form = "read" if "diff" in words else "push" if "push" in words else "git-other"
        return verdict(form, False,
                       ("only the one git diff read and the hardened push may be approved; " if form == "git-other"
                        else "") +
                       "a held git read or push must start git -C <workspace>, naming the worker's own "
                       "workspace exactly as an absolute path, so git runs in the repo whose config "
                       "the coordinator checks; no -C, another folder, a relative path or .. is denied",
                       f"run git only as the read form ({READ_FORM}) or the push form ({PUSH_FORM}), "
                       "with your workspace's full path after -C")
    if not PLAIN_RE.fullmatch(rest):
        return verdict("git-other", False,
                       "the command holds a character neither safe form uses (a quote, $, `, ;, &, |, "
                       "a redirect or a glob), which could change it or start another command",
                       f"run git only as the read form ({READ_FORM}) or the push form ({PUSH_FORM})")
    words = ["git"] + rest.split()

    # The read.
    if "diff" in words:
        if (words[:len(READ_WORDS)] == READ_WORDS and len(words) == len(READ_WORDS) + 2
                and words[-1] == "--"):
            # The closing "--" makes git take the range as revisions only. Without it, a range word
            # that names no commit but a file reads that file in the working tree, and its filter runs.
            if RANGE_RE.fullmatch(words[-2]):
                return verdict("read", True, "the one safe git read: two commits, no pager, no lazy fetch, "
                               "no external diff, no textconv, no file monitor, no inline submodule diff")
        tail = words[len(READ_WORDS):]
        if words[:len(READ_WORDS)] == READ_WORDS and (
                tail in ([], ["--"]) or (len(tail) <= 2 and not RANGE_RE.fullmatch(tail[0]))):
            return verdict("read", False, "the read must compare two commits, written <rev>...<rev> or "
                           "<rev>..<rev> and then --; no revision, one name, two names or a path reads the "
                           "working tree, which can run a filter the worker set", f"use exactly: {READ_FORM}")
        missing = [w for w in READ_WORDS[1:] + ["--"] if w not in words and w != "-c"]
        why = ("the held git read is safe only written exactly as the one form, with nothing added "
               "or left out" + (f"; missing {', '.join(missing)}" if missing else "; it has other or "
                                "reordered options"))
        return verdict("read", False, why, f"use exactly: {READ_FORM}")

    # The push.
    if "push" in words:
        expected = ["git"] + PUSH_OPTIONS + ["push"] + PUSH_FLAGS + ["origin"]
        if words[:len(expected)] == expected and len(words) == len(expected) + 1:
            src, sep, dst = words[-1].partition(":")
            own = f"refs/heads/{branch}"
            if not sep or src != own or dst != own:
                return verdict("push", False, "the push must name the worker's own branch, written "
                               "refs/heads/<own branch>:refs/heads/<own branch>, and nothing else",
                               f"use exactly: {PUSH_FORM}")
            if branch.lower() in PROTECTED:
                return verdict("push", False, f"never push to {branch} (decision 23)",
                               "push only your own task branch")
            return verdict("push", True, "the hardened push of the worker's own branch: no hooks, no "
                           "worker ssh command or credential helper, no signing, no submodules. Check "
                           "the repo's config with push-config before approving")
        missing = []
        for i in range(1, len(PUSH_OPTIONS), 2):
            opt = PUSH_OPTIONS[i]
            if not any(words[j] == "-c" and words[j + 1] == opt for j in range(len(words) - 1)):
                missing.append(f"-c {opt}")
        missing += [f for f in PUSH_FLAGS if f not in words]
        why = ("a held push is safe only written exactly as the hardened form" +
               (f"; missing {', '.join(missing)}" if missing else "; it has other or reordered words"))
        return verdict("push", False, why, f"use exactly: {PUSH_FORM}")

    return verdict("git-other", False,
                   "only the one git diff read and the hardened push may be approved: any other git "
                   "command (log, show, status and the rest) can run a program the worker set in the "
                   "repo's config",
                   f"use the read form ({READ_FORM}) or the push form ({PUSH_FORM}), or ask the coordinator")


def config_refusal(workspace):
    """None when the repo's own config, read in <workspace>, names nothing a held git read or push
    could run; otherwise the reason."""
    if not workspace_ok(workspace) or not os.path.isdir(workspace):
        return ("the workspace is not an absolute folder with plain characters (no quote, $, ~, glob, "
                ". or .. part, or trailing slash)")
    if not WORKSPACE_SH.is_file():
        return f"cannot find {WORKSPACE_SH}"
    r = subprocess.run(["/bin/bash", "-c", '. "$1" && repo_config_runs_nothing "$2"', "_",
                        str(WORKSPACE_SH), workspace],
                       capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode != 0:
        return r.stderr.strip() or "the repo's config check refused"
    # An included file is read wherever git reads the config, and an includeIf condition (gitdir,
    # onbranch, hasconfig:remote.*.url) can switch it on later. The repo's own config may name none.
    r = subprocess.run(SAFE_GIT + ["-C", workspace, "config", "--null", "--show-scope",
                                   "--get-regexp", INCLUDE_KEYS],
                       capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode not in (0, 1):
        return "git could not read the repo's config"
    keys = [(sc, k) for sc, k, _ in config_entries(r.stdout) if sc in ("local", "worktree")]
    if keys:
        return ("the repo's config includes another file, whose keys this check would not see "
                "before git does: " + ", ".join(sorted({f"{k} ({sc})" for sc, k in keys})))
    # A partial clone fetches a missing object from its promisor remote during a read, with that
    # remote's transport programs. The kit's list does not name it, so it is refused here.
    r = subprocess.run(SAFE_GIT + ["-C", workspace, "config", "--null", "--show-scope",
                                   "--get-regexp", PROMISOR_KEYS],
                       capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode not in (0, 1):
        return "git could not read the repo's config"
    keys = config_entries(r.stdout)
    if keys:
        return ("the repo's config sets up a partial clone, whose lazy fetch could run a program: "
                + ", ".join(sorted({f"{k} ({sc})" for sc, k, _ in keys})))
    return None


def config_entries(text):
    parts = text.split("\0")
    return [(scope, *entry.partition("\n")[::2]) for scope, entry in zip(parts[0::2], parts[1::2])]


def read_config(workspace):
    why = config_refusal(workspace)
    if why:
        return out({"safe": False, "why": why}, 1)
    return out({"safe": True, "why": "the repo's config names no program and sets up no partial clone"}, 0)


def push_config(workspace, repo):
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo):
        return usage("--repo must be <owner>/<name>")
    why = config_refusal(workspace)
    if why:
        return out({"safe": False, "why": why}, 1)
    # Any remote: a remote-side program, a vcs helper, or a url git would reach with a local
    # program (a local path or file://, which runs receive-pack on this Mac; <transport>::, which
    # runs git-remote-<transport>, ext:: and fd:: among them).
    r = subprocess.run(SAFE_GIT + ["-C", workspace, "config", "--null", "--show-scope",
                                   "--get-regexp", REMOTE_RUN_KEYS],
                       capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode not in (0, 1):
        return out({"safe": False, "why": "git could not read the repo's config"}, 1)
    bad = []
    for scope, key, value in config_entries(r.stdout):
        if key.endswith((".url", ".pushurl")):
            if "::" in value or not NETWORK_URL_RE.fullmatch(value):
                bad.append(f"{key} is a local path or a remote helper ({scope})")
        else:
            bad.append(f"{key} ({scope})")
    if bad:
        return out({"safe": False, "why": "a remote names a program or helper git would run on this "
                    "Mac: " + ", ".join(sorted(set(bad)))}, 1)
    r = subprocess.run(SAFE_GIT + ["-C", workspace, "config", "--null", "--show-scope",
                                   "--get-regexp", r"^remote\.origin\."],
                       capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode not in (0, 1):
        return out({"safe": False, "why": "git could not read the repo's config"}, 1)
    urls, others = [], []
    for scope, key, value in config_entries(r.stdout):
        if key == "remote.origin.url":
            urls.append(value)
        elif key not in REMOTE_KEYS_ALLOWED:
            others.append(f"{key} ({scope})")
    if others:
        return out({"safe": False, "why": "remote origin has keys that change where or how a push "
                    "goes: " + ", ".join(sorted(set(others)))}, 1)
    good = {f"https://github.com/{repo}", f"https://github.com/{repo}.git"}
    if len(urls) != 1 or urls[0] not in good:
        return out({"safe": False, "why": f"remote origin must have one url, https://github.com/{repo}(.git); "
                    f"it has {len(urls)}" + ("" if len(urls) != 1 else ", a different one")}, 1)
    return out({"safe": True, "why": "the repo's config names no program and origin is the repo's own GitHub url"}, 0)


def main(argv):
    if len(argv) < 2 or argv[1] not in ("classify", "read-config", "push-config"):
        return usage("usage: held-git.py classify --branch <b> --workspace <dir> --command-file <f> | "
                     "read-config --workspace <dir> | push-config --workspace <dir> --repo <owner/name>")
    opts, rest = {}, argv[2:]
    while rest:
        if len(rest) < 2 or not rest[0].startswith("--"):
            return usage(f"bad arguments: {' '.join(rest)}")
        opts[rest[0]] = rest[1]
        rest = rest[2:]
    if argv[1] == "classify":
        if set(opts) != {"--branch", "--workspace", "--command-file"}:
            return usage("classify needs --branch, --workspace and --command-file")
        if not branch_ok(opts["--branch"]):
            return usage("--branch is not a plain branch name")
        if not workspace_ok(opts["--workspace"]):
            return usage("--workspace is not an absolute path with plain characters (no quote, $, ~, "
                         "glob, . or .. part, or trailing slash)")
        try:
            text = Path(opts["--command-file"]).read_text(encoding="utf-8", errors="replace")
        except OSError as e:
            return usage(f"cannot read the command file: {e}")
        return classify(opts["--branch"], opts["--workspace"], text)
    if argv[1] == "read-config":
        if set(opts) != {"--workspace"}:
            return usage("read-config needs --workspace")
        return read_config(opts["--workspace"])
    if set(opts) != {"--workspace", "--repo"}:
        return usage("push-config needs --workspace and --repo")
    return push_config(opts["--workspace"], opts["--repo"])


if __name__ == "__main__":
    sys.exit(main(sys.argv))
