#!/usr/bin/env python3
"""Checks for scripts/make_bank.py with no model: the template when no brain is here, drafts read from a saved
answer (made up below, never shipped) and checked the app's way, bad drafts flagged, and lessons.json untouched.
    python3 scripts/check_make_bank.py
"""
import hashlib
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LESSONS = os.path.join(ROOT, "EnglishPartner", "Lessons", "lessons.json")
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import make_bank  # noqa: E402

failures, checks = [], 0


def check(ok, what):
    global checks
    checks += 1
    if not ok:
        failures.append(what)
        print("FAIL:", what)


def run(*args, env=None):
    p = subprocess.run([sys.executable, os.path.join(ROOT, "scripts", "make_bank.py"), *args], capture_output=True,
                       text=True, env={**os.environ, **(env or {})})
    return p.returncode, p.stdout, p.stderr


before = hashlib.sha256(open(LESSONS, "rb").read()).hexdigest()
ANSWER = """1. Q: What would you like to drink today?
Simpler: What drink do you want?
Hint: I'd like a small latte, please.
Hint: Can I have a cold coffee with ice?
Goal: order
Keywords: latte; cold+coffee

2. Q: Would you like to know the price before you order?
Simpler: Want the price?
Hint: Yes, how much is a large cappuccino here?
Hint: Yes please, I would really like to know the total price of everything today.
Goal: price
Keywords: how much

Q: Do you want a muffin with that?
Simpler: A muffin?
Hint: Yes, I'll take one.
Hint: No thanks, just the coffee.
Goal: dessert
Keywords: muffin

Q: Is there anything else?
Hint: No, that's all.
"""

with tempfile.TemporaryDirectory() as home:
    check(subprocess.run([sys.executable, "-c", "import sys; sys.path.insert(0, 'scripts'); import make_bank; "
                          "sys.exit(make_bank.gguf('smarter') is not None)"], cwd=ROOT,
                         env={**os.environ, "HOME": home, "SAYBOL_GGUF_DIR": home}).returncode == 0, "no GGUF here: no brain")
    rc, out, err = run("a2-coffee-wifi", env={"HOME": home, "SAYBOL_GGUF_DIR": home})
    t = json.loads(out) if rc == 0 else {}
    check(rc == 0 and "template" in err, f"no brain: a template, exit 0 ({rc}, {err})")
    check([q["goal"] for q in t.get("questions", [])] == ["order", "price", "wifi"], "the template has one entry per goal")
    check(all(q["question"] == "" and q["hints"] == ["", ""] for q in t.get("questions", [])), "the template is empty")
    rc, out, _ = run("a2-coffee-wifi", "--template")
    check(rc == 0 and json.loads(out)["id"] == "a2-coffee-wifi", "--template")

    drafts = make_bank.parse(ANSWER)
    check([d["goal"] for d in drafts] == ["order", "price", "dessert"], f"three whole blocks read, the partial one left out: {drafts}")
    check(drafts and drafts[0]["keywords"] == [["latte"], ["cold", "coffee"]], "keyword groups and + inside one")
    check(drafts and drafts[0]["hints"] == ["I'd like a small latte, please.", "Can I have a cold coffee with ice?"], "two hints")
    system, user = make_bank.prompt(make_bank.lesson("a2-coffee-wifi"), 15)
    check("Write 15 different questions" in user and "- wifi:" in user and "first person" in user, "the prompt names count, goals, rules")

    answer = os.path.join(home, "answer.txt")
    with open(answer, "w") as f:
        f.write(ANSWER)
    rc, out, err = run("a2-coffee-wifi", "--answer", answer)
    got = json.loads(out)["questions"] if rc == 0 else []
    check(rc == 0 and len(got) == 3 and "Drafts only" in err, f"drafts from a saved answer: {rc} {err}")
    check(got and got[0]["problems"] == [], f"a good draft has no problem: {got[:1]}")
    check(len(got) > 1 and any("1-10 words" in p for p in got[1]["problems"]), f"a long hint is flagged: {got[1:2]}")
    check(len(got) > 2 and any("no goal dessert" in p for p in got[2]["problems"]), f"an unknown goal is flagged: {got[2:3]}")
    with open(answer, "w") as f:
        f.write("Sure! Here are some questions you could ask.\n")
    rc, _, _ = run("a2-coffee-wifi", "--answer", answer)
    check(rc == 1, f"an answer with nothing readable: exit 1 ({rc})")
    check(run("no-such-lesson", "--template")[0] == 2 and run()[0] == 2, "an unknown lesson or no lesson: exit 2")
    check(run("a2-coffee-wifi", "--brain", "huge")[0] == 2, "an unknown brain: exit 2")

check(hashlib.sha256(open(LESSONS, "rb").read()).hexdigest() == before, "lessons.json untouched")
print(f"{checks} checks")
if checks < 17:
    sys.exit(f"FAIL: only {checks} checks ran, expected at least 17")
print("make_bank checks passed" if not failures else f"{len(failures)} make_bank check(s) failed")
sys.exit(1 if failures else 0)
