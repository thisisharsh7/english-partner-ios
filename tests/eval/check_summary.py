#!/usr/bin/env python3
"""Asserts on summary.py's verdicts with made-up result folders, no model (checks_can_fail.md 5.5): a failed,
timed-out, skipped, missing or <error> step never ends as a pass. Also its --against deltas on a made-up baseline:
worse and better each the right way round, a changed set size compared as percents, and no exit code change.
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
            os.makedirs(os.path.dirname(os.path.join(d, name)), exist_ok=True)
            with open(os.path.join(d, name), "w") as f:
                f.write(text)
        flags = [os.path.join(d, x[5:]) if x.startswith("@dir/") else x for x in flags]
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

# Deltas against a baseline: the run above has 0/49 false corrections (main only, so no sum) and recall main 49/50.
HELD = "canary ok: x\n== Apple FM\n| false corrections on correct lines (shown) | 0/19 | <= 1 |\n| error recall (flagged with a valid fix) | 17/17 = 100% | >= 85% |\n"
FRESH = "canary ok: x\n== Apple FM\n| false corrections on correct lines (shown) | 2/24 | <= 1 |\n| error recall (flagged with a valid fix) | 20/23 = 87% | >= 85% |\n"
three = {**ok, "apple.corr_heldout.txt": HELD, "apple.corr_fresh.txt": FRESH}
BASE = "# made up\nbrain: apple\ndate: 2026-10-06\ncommit: abc1234\nmode: quick\nfalse corrections: 1/92\n" \
       "recall main: 96%\nrecall fresh: 91%\nempty praise: 1/1\nfirst token median: 6.58 s\n"
rc, out = summary({**three, "base/apple.txt": BASE}, "--against", "@dir/base")
table = out.split("Against the baseline", 1)[-1]
check(rc == 0, f"deltas never change the exit code: rc {rc}")
check("| Standard (Apple FM) | baseline run | 2026-10-06 quick at abc1234 |" in table, "the baseline's date and commit show")
check("| false corrections | 1/92 | 2/92 | +1 worse |" in table, f"more false corrections is worse:\n{table}")
check("| recall main | 96% | 49/50 | +2 pts better |" in table, f"higher recall is better, a percent against a share:\n{table}")
check("| recall fresh | 91% | 20/23 | -4 pts worse |" in table, f"lower recall is worse:\n{table}")
check("| empty praise | 1/1 | 0/1 | -1 better |" in table, f"less empty praise is better:\n{table}")
check("first token" not in table and "recall held-out" not in table, "a number missing on either side is left out")
rc, out = summary({**three, "base/apple.txt": BASE.replace("1/92", "2/92")}, "--against", "@dir/base")
check("| false corrections | 2/92 | 2/92 | 0 same |" in out, "an unchanged number is the same")
rc, out = summary({**three, "base/apple.txt": BASE.replace("1/92", "1/80")}, "--against", "@dir/base")
check("| false corrections | 1/80 | 2/92 | +1 pts worse |" in out, f"a set that changed size is compared as percents:\n{out}")
rc, out = summary(three, "--against", "@dir/none")
check("no brain here has a baseline number" in out and rc == 0, "no baseline file: said so, run unaffected")
rc, out = summary(three)
check("Against the baseline" not in out, "no --against: no deltas")

# Rule breaks the prompts forbid, on hand-written replies (tests/coach/breaks.tsv): every break counted, no look-alike.
BREAKS = open(os.path.join(HERE, "..", "coach", "breaks.tsv")).read()
rc, out = summary({**ok, "apple.coach.tsv": BREAKS})
check("coach rule breaks: long replies 3/21, mid-call corrections 4/21, made-up facts 4/21" in out,
      f"each hand-written break counted once:\n{out}")
fine = "".join(l + "\n" for l in BREAKS.splitlines() if l.split("\t")[2] == "ok")
rc, out = summary({**ok, "apple.coach.tsv": fine})
check("coach rule breaks: long replies 0/10, mid-call corrections 0/10, made-up facts 0/10" in out,
      f"look-alikes (advice, an AI with no family, the learner's mom) not counted:\n{out}")

print(f"{checks} checks")
if checks < 24:
    sys.exit(f"FAIL: only {checks} checks ran, expected at least 24")
print("summary checks passed" if not failures else f"{len(failures)} summary check(s) failed")
sys.exit(1 if failures else 0)
