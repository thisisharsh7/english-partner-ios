#!/usr/bin/env python3
"""Checks for scripts/tag_good.sh and scripts/bisect_traces.sh (known_good_references_for_agents.md R5) in a temporary
git repo, never this one: the tag is annotated, named good-<date>, not moved, local unless --push; the bisect starts
at the newest good tag, finds the first bad commit, skips commits its check can't judge (STALE) and leaves the repo
as it was. A fake scripts/check_traces.sh stands in: it fails when broken.txt says yes, exits 3 when stale.txt does.
    python3 scripts/check_good_tags.py
"""
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
failures, checks = [], 0

FAKE_CHECK = """#!/bin/sh
grep -q yes stale.txt 2>/dev/null && exit 3
grep -q yes broken.txt && exit 1
exit 0
"""


def check(ok, what):
    global checks
    checks += 1
    if not ok:
        failures.append(what)
        print("FAIL:", what)


def git(repo, *args):
    return subprocess.run(["git", "-C", repo, *args], capture_output=True, text=True, check=True).stdout.strip()


def sh(repo, script, *args, stdin=""):
    p = subprocess.run(["sh", os.path.join(repo, "scripts", script), *args], capture_output=True, text=True, input=stdin,
                       cwd=repo, timeout=50)
    return p.returncode, p.stdout + p.stderr


def commit(repo, msg, broken="no", stale="no"):
    with open(os.path.join(repo, "broken.txt"), "w") as f:
        f.write(broken + "\n")
    with open(os.path.join(repo, "stale.txt"), "w") as f:
        f.write(stale + "\n")
    with open(os.path.join(repo, "history.txt"), "a") as f:
        f.write(msg + "\n")  # every commit changes something
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", msg)
    return git(repo, "rev-parse", "HEAD")


def make_repo(base, name):
    repo = os.path.join(base, name)
    os.makedirs(os.path.join(repo, "scripts"))
    for s in ("tag_good.sh", "bisect_traces.sh"):
        shutil.copy(os.path.join(ROOT, "scripts", s), os.path.join(repo, "scripts", s))
    with open(os.path.join(repo, "scripts", "check_traces.sh"), "w") as f:
        f.write(FAKE_CHECK)
    git(repo, "init", "-q", "-b", "main")
    for k, v in (("user.name", "Check"), ("user.email", "check@example.invalid"), ("commit.gpgsign", "false"),
                 ("tag.gpgsign", "false")):
        git(repo, "config", k, v)
    return repo


def main():
    base = tempfile.mkdtemp(prefix="check_good_tags.")
    try:
        remote = os.path.join(base, "remote.git")
        subprocess.run(["git", "init", "-q", "--bare", remote], check=True)
        repo = make_repo(base, "repo")
        git(repo, "remote", "add", "origin", remote)
        c1 = commit(repo, "first, good")
        c2 = commit(repo, "second, good")
        c3 = commit(repo, "check can't judge", stale="yes")
        c4 = commit(repo, "still good")
        c5 = commit(repo, "the break", broken="yes")
        commit(repo, "after the break", broken="yes")

        # No tag yet: the bisect has nowhere to start.
        code, out = sh(repo, "bisect_traces.sh")
        check(code == 2 and "no good-* tag" in out, f"no good tag: exit 2, got {code}: {out}")

        # Tagging: asks first, refuses on no, annotated, named by date, local only.
        code, out = sh(repo, "tag_good.sh", "--date", "2026-11-19", c1, stdin="n\n")
        check(code == 1 and git(repo, "tag", "--list") == "", f"answering no tags nothing: {code} {out}")
        code, out = sh(repo, "tag_good.sh", "--date", "2026-11-19", "--note", "call felt right", c1, stdin="y\n")
        check(code == 0 and git(repo, "tag", "--list") == "good-2026-11-19", f"yes tags it: {code} {out}")
        check(git(repo, "cat-file", "-t", "good-2026-11-19") == "tag", "the tag is annotated")
        check(git(repo, "rev-parse", "good-2026-11-19^{commit}") == c1, "the tag marks the commit given")
        check("Known good on the phone, 2026-11-19: call felt right" in git(repo, "tag", "-n5", "good-2026-11-19"),
              "the tag message names the day and the note")
        check(subprocess.run(["git", "--git-dir", remote, "tag", "--list"], capture_output=True, text=True).stdout == "",
              "not pushed without --push")
        code, out = sh(repo, "tag_good.sh", "--yes", "--date", "2026-11-19", c2)
        check(code == 1 and git(repo, "rev-parse", "good-2026-11-19^{commit}") == c1, f"an existing tag isn't moved: {out}")
        code, out = sh(repo, "tag_good.sh", "--yes", "--date", "2026-11-19", c1)
        check(code == 0 and "already marks" in out, "the same commit again is fine")
        code, out = sh(repo, "tag_good.sh", "--yes", "--date", "19-11-2026", c2)
        check(code == 2, "a malformed date is refused")
        code, out = sh(repo, "tag_good.sh", "--yes", "--date", "2026-11-20", "--push", c2)
        pushed = subprocess.run(["git", "--git-dir", remote, "tag", "--list"], capture_output=True, text=True).stdout.split()
        check(code == 0 and pushed == ["good-2026-11-20"], f"--push pushes that one tag: {pushed} {out}")

        # Bisect: from the newest good tag (c2), skipping the commit that can't be judged, to the first bad one.
        head = git(repo, "rev-parse", "HEAD")
        code, out = sh(repo, "bisect_traces.sh")
        check(code == 0 and f"{c5} is the first bad commit" in out, f"the first bad commit is found: {code} {out}")
        check("good-2026-11-20" in out, "it starts at the newest good tag")
        check(git(repo, "rev-parse", "HEAD") == head and git(repo, "rev-parse", "--abbrev-ref", "HEAD") == "main",
              "the repo is back where it was")
        check(not os.path.exists(os.path.join(repo, ".git", "BISECT_LOG")), "the bisect is reset")
        code, out = sh(repo, "bisect_traces.sh", "--good", "good-2026-11-19")
        check(code == 0 and f"{c5} is the first bad commit" in out, f"--good picks the start: {out}")

        # Commits the check can't judge (STALE) are skipped, never blamed: the break after them is found.
        repo2 = make_repo(base, "repo2")
        d1 = commit(repo2, "good")
        stale = [commit(repo2, f"can't judge {i}", stale="yes") for i in range(3)]
        commit(repo2, "good again")
        d6 = commit(repo2, "the break", broken="yes")
        sh(repo2, "tag_good.sh", "--yes", "--date", "2026-11-19", d1)
        code, out = sh(repo2, "bisect_traces.sh")
        check(code == 0 and f"{d6} is the first bad commit" in out and not any(f"{s} is the first bad" in out for s in stale),
              f"a STALE commit isn't blamed: {out}")
        check("can't judge this commit" in out, "a STALE commit is reported as skipped")

        # Nothing to do, a dirty tree, and a missing folder.
        clean = make_repo(base, "clean")
        e1 = commit(clean, "good")
        commit(clean, "good too")
        sh(clean, "tag_good.sh", "--yes", "--date", "2026-11-19", e1)
        code, out = sh(clean, "bisect_traces.sh")
        check(code == 0 and "nothing to bisect" in out, f"HEAD passes: nothing to bisect: {out}")
        with open(os.path.join(repo, "broken.txt"), "w") as f:
            f.write("edited\n")
        code, out = sh(repo, "bisect_traces.sh")
        check(code == 1 and "commit or stash" in out, f"a dirty tree is refused: {out}")
        git(repo, "checkout", "-q", "--", "broken.txt")
        code, out = sh(repo, "bisect_traces.sh", os.path.join(base, "no-such-call"))
        check(code == 2 and "no folder" in out, f"a missing folder is refused: {out}")
    finally:
        shutil.rmtree(base, ignore_errors=True)

    # This repo is never tagged by the check.
    print(f"{checks} checks")
    if checks < 20:
        print(f"FAIL: only {checks} checks ran (expected 20+)")
        sys.exit(1)
    if failures:
        print(f"{len(failures)} good-tag check(s) failed")
        sys.exit(1)
    print("good-tag checks passed")


if __name__ == "__main__":
    main()
