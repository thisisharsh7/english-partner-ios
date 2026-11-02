#!/usr/bin/env python3
"""Asserts on the call capture kit with the hand-written calls in tests/calls/, no phone (known_good_references_for_agents.md R1):
call_summary.py's numbers for the good and bad-missed-words calls, the side-by-side, every pattern it reads still
printed by the Swift sources, and capture_call.sh's exits against tests/calls/fake_devicectl.sh.

    python3 scripts/check_call_summary.py
"""
import glob
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import call_summary  # noqa: E402

CALLS = os.path.join(ROOT, "tests", "calls")
MIN_CHECKS = 100
failures, checks = [], 0


def check(ok, what):
    global checks
    checks += 1
    if not ok:
        failures.append(what)
        print("FAIL:", what)


good = call_summary.summarise(os.path.join(CALLS, "good"))
bad = call_summary.summarise(os.path.join(CALLS, "bad-missed-words"))
want_good = {"lines": 32, "calls": 1, "turns": 4, "maya": 5, "turn_started": 2, "early": 1, "pause": 1, "pause_empty": 0,
             "bargein_stop": 1, "cut_off": 1, "echo_retry": 0, "drops": 0, "errors": 0, "tap_first_word": [1.78],
             "first_word": [2.1, 2.3, 1.9], "pacing_wait": [0.9, 1.6], "recap": [3.4], "kokoro": [], "span": 34.1,
             "learner_to_maya": [1.25, 0.72, 2.15, 0.3], "smarter_load": [], "smarter_free": [], "build": "abc1234", "practice_calls": 1,
             "routes": {"brain": 3, "repeat": 1}, "log_seconds": 25, "log_bargeIns": 1, "log_firstWord": 2.1}
want_bad = {"lines": 24, "turns": 1, "maya": 2, "pause_empty": 1, "unheard": 2, "early_dropped": 1, "ignored_fillers": 1,
            "ignored_no_words": 1, "ignored_echo": 0, "bargein_ignored": 1, "drops": 6, "errors": 2, "echo_retry": 1,
            "route_change": 1, "kokoro": [9.8], "smarter_load": [0.62], "smarter_free": [(3400, 3380)], "tap_first_word": [12.9], "first_token": [], "span": 43.6,
            "build": "def5678 (uncommitted changes)", "practice_calls": 1, "routes": {"brain": 1}, "log_droppedTurns": 2}
for name, got, want in (("good", good, want_good), ("bad-missed-words", bad, want_bad)):
    for key, value in want.items():
        check(got.get(key) == value, f"{name}: {key} is {got.get(key)!r}, expected {value!r}")

# practice_log: only the calls of this capture (good's file also holds an older call from the day before).
check(call_summary.practice(os.path.join(CALLS, "good", "practice_log.json"), None)[-1]["seconds"] == 25,
      "practice() without a start time keeps the last call")
check(call_summary.practice(os.path.join(CALLS, "missing.json"), None) is None, "practice() of a missing file is None")
check(call_summary.pct([3, 1, 2], 0.5) == 2 and call_summary.pct([], 0.5) is None, "pct nearest rank")

# Printing: one call, two side by side (with a difference column), and usage on a bad folder.
def summary(*dirs):
    p = subprocess.run([sys.executable, os.path.join(ROOT, "scripts", "call_summary.py"), *dirs], capture_output=True, text=True)
    return p.returncode, p.stdout


rc, out = summary(os.path.join(CALLS, "good"))
check(rc == 0 and "call good" in out and "1.78 / 1.78 s (1)" in out, f"one call prints: rc {rc}")
check("Wait, one thing" not in out and "mangoes" not in out.lower(), "the summary never prints the words said")
rc, out = summary(os.path.join(CALLS, "good"), os.path.join(CALLS, "bad-missed-words"))
row = next((line for line in out.splitlines() if "drops (all below)" in line), "")
check(rc == 0 and row.split()[-1] == "+6", f"side by side shows the drops difference: {row!r}")
check("3400 -> 3380 MB" in out and "correct format" not in out, "side by side shows free memory around the Smarter load")
rc, out = summary(os.path.join(CALLS, "nowhere"))
check(rc == 2, f"a missing folder is a usage error: rc {rc}")

# Every pattern call_summary reads must still be printed by the app, or a renamed line reads as zero.
swift = "".join(open(p).read() for p in glob.glob(os.path.join(ROOT, "EnglishPartner", "**", "*.swift"), recursive=True))
patterns = call_summary.COUNTS + call_summary.DROPS + call_summary.TIMINGS + call_summary.ERRORS
for row in patterns:
    check(row[-1] in swift, f"pattern {row[0]!r} not in the Swift sources: {row[-1]}")

# capture_call.sh against the fake devicectl: exit codes and what lands in the folder.
def capture(phone, *args):
    with tempfile.TemporaryDirectory() as d:
        env = dict(os.environ, SAYBOL_EVAL=d, SAYBOL_DEVICECTL=os.path.join(CALLS, "fake_devicectl.sh"), FAKE_PHONE=phone)
        p = subprocess.run(["bash", os.path.join(ROOT, "scripts", "capture_call.sh"), *args], env=env, capture_output=True,
                           text=True, stdin=subprocess.DEVNULL, timeout=60)
        folders = sorted(glob.glob(os.path.join(d, "calls", "*")))
        files = sorted(os.listdir(folders[0])) if folders else []
        summ = call_summary.summarise(folders[0]) if folders else {}
        tdir = os.path.join(folders[0], "traces") if folders else ""
        traced = sorted(os.listdir(tdir)) if os.path.isdir(tdir) else []
        trace_ok = traced == [TRACE] and open(os.path.join(tdir, TRACE)).read() == open(os.path.join(CALLS, "good", TRACE)).read()
        return p.returncode, files, summ, folders, traced, trace_ok


TRACE = "2026-10-16T04-30-09Z.jsonl"
rc, files, summ, folders, traced, trace_ok = capture("ok", "good", "made a call", "nothing")
check(rc == 0, f"capture ok: rc {rc}")
check(files == ["build.txt", "console.log", "notes.txt", "practice_log.json", "progress.json", "traces"], f"capture files: {files}")
check(traced == ["2026-10-16T04-30-09Z.jsonl"] and trace_ok, f"the turn trace named in the console is copied: {traced}")
check(folders and folders[0].endswith("-good"), f"capture folder named <date>-<label>: {folders}")
check(summ.get("turns") == 4 and summ.get("first_word") == [2.1, 2.3, 1.9], f"captured console is timestamped and readable: {summ.get('turns')}")
check(summ.get("practice_calls") is not None, "captured practice_log is read")
for phone, args, code in (("absent", ["good"], 3), ("locked", ["good"], 4), ("launchfail", ["good"], 5),
                          ("ok", ["Bad Label"], 2), ("ok", [], 2)):
    rc, *_ = capture(phone, *args)
    check(rc == code, f"capture with phone {phone} and {args}: rc {rc}, expected {code}")
rc, files, *_ = capture("notrace", "good", "made a call", "nothing")
check(rc == 1 and "practice_log.json" in files, f"a trace that can't be copied is a capture with something missing: rc {rc}")

print(f"{checks} checks")
if checks < MIN_CHECKS:
    sys.exit(f"FAIL: only {checks} checks ran, expected at least {MIN_CHECKS}")
print("call summary checks passed" if not failures else f"{len(failures)} call summary check(s) failed")
sys.exit(1 if failures else 0)
