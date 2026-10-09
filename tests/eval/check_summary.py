#!/usr/bin/env python3
"""Asserts on summary.py's verdicts with made-up result folders, no model (checks_can_fail.md 5.5): a failed,
timed-out, skipped, missing or <error> step never ends as a pass.
    python3 tests/eval/check_summary.py
"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
MAIN = "canary ok: the brain fixes it\n== Apple FM\n| false corrections on correct lines (shown) | 0/49 | <= 1 |\n| error recall (flagged with a valid fix) | 49/50 = 98% | >= 85% |\n"
COACH = "apple\tp1\tnormal\tHi\tHello there.\n"
failures, checks = [], 0


def summary(files, *flags):
    with tempfile.TemporaryDirectory() as d:
        for name, text in files.items():
            with open(os.path.join(d, name), "w") as f:
                f.write(text)
        p = subprocess.run([sys.executable, os.path.join(HERE, "summary.py"), d, *flags], capture_output=True, text=True)
        return p.returncode, p.stdout


def check(ok, what):
    global checks
    checks += 1
    if not ok:
        failures.append(what)
        print("FAIL:", what)


ok = {"logic.txt": "check_lessons PASS\n", "logic.check_lessons.log": "canary ok: self-harm is caught\n", "steps.txt": "apple corr_main.txt PASS\napple coach.tsv PASS\n",
      "apple.corr_main.txt": MAIN, "apple.coach.tsv": COACH}
rc, out = summary(ok)
check(rc == 0 and "RESULT: 3 pass, 0 fail, 0 skip, 0 timeout" in out, f"all passed: rc {rc}")
rc, out = summary({**ok, "logic.txt": "check_lessons FAIL\n"})
check(rc == 1 and "FAIL: logic check_lessons" in out, f"a failed logic check fails the run: rc {rc}")
rc, out = summary({**ok, "steps.txt": "apple corr_main.txt TIMEOUT\napple coach.tsv PASS\n", "apple.corr_main.txt": ""})
check(rc == 1 and "| TIMEOUT |" in out and "TIMEOUT: apple corr_main.txt" in out, f"a timeout shows and fails: rc {rc}")
rc, out = summary({**ok, "steps.txt": ok["steps.txt"] + "basic all SKIP\n", "basic.skip": "no GGUF\n"})
check(rc == 3 and "SKIP: basic all" in out, f"a skip is not a pass: rc {rc}")
rc, out = summary({**ok, "steps.txt": ok["steps.txt"] + "basic all SKIP\n", "basic.skip": "no GGUF\n"}, "--allow-skip")
check(rc == 0, f"--allow-skip: rc {rc}")
rc, out = summary({**ok, "apple.corr_main.txt": "== Apple FM\n"})
check(rc == 1 and "| MISSING |" in out, f"a step that passed but left no result fails: rc {rc}")
rc, out = summary({**ok, "apple.coach.tsv": COACH + "apple\tp2\tbait\tHi\t<error timeout>\n"})
check(rc == 1 and "FAIL: apple coach.tsv" in out, f"an <error> reply is not a clean one: rc {rc}")
rc, out = summary({**ok, "apple.coach.tsv": ""})
check(rc == 1, f"a coach file with no rows fails: rc {rc}")
rc, out = summary({**ok, "apple.corr_main.txt": MAIN.replace("canary ok", "CANARY MISS")})
check(rc == 1 and "FAIL: apple corr_main.txt" in out, f"a corrections result without its canary fails: rc {rc}")
rc, out = summary({**ok, "logic.check_lessons.log": "All lesson checks passed.\n"})
check(rc == 1 and "FAIL: logic check_lessons" in out, f"check_lessons without canary lines fails: rc {rc}")
rc, out = summary({k: v for k, v in ok.items() if k != "logic.txt"})
check(rc == 1 and "FAIL: logic checks" in out, f"no logic results fails: rc {rc}")

print(f"{checks} checks")
if checks < 11:
    sys.exit(f"FAIL: only {checks} checks ran, expected at least 11")
print("summary checks passed" if not failures else f"{len(failures)} summary check(s) failed")
sys.exit(1 if failures else 0)
