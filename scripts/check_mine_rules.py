#!/usr/bin/env python3
"""Asserts on scripts/mine_rules.py with the hand-made recordings in tests/mine_rules/ (no model; ai_once_replay_as_code.md
R3): which edits two sources agree on, which keepsMeaning drops, which the code rules already make, that one source's
edits and the judged sets (fresh.json, spoken.json) are never mined, and the generated lines.

    python3 scripts/check_mine_rules.py
"""
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import mine_rules  # noqa: E402

FIX = os.path.join(ROOT, "tests", "mine_rules")
A, B = os.path.join(FIX, "a.json"), os.path.join(FIX, "b.json")
MIN_CHECKS = 25
failures, checks = [], 0


def check(ok, what):
    global checks
    checks += 1
    if not ok:
        failures.append(what)
        print("FAIL:", what)


def mine(*args, env=None):
    p = subprocess.run([sys.executable, os.path.join(ROOT, "scripts", "mine_rules.py"), *args], capture_output=True, text=True,
                       timeout=300, env=dict(os.environ, **(env or {})))
    return p.returncode, p.stdout + p.stderr


rc, out = mine(A, B, "--json")
check(rc == 0, f"two recordings: exit {rc}\n{out[-800:]}")
r = json.loads(out) if rc == 0 else {"edits": [], "sources": []}
table = {e["edit"]: e["lines"] for e in r["edits"]}
check(r["sources"] == ["fixture-a", "fixture-b"], f"sources: {r['sources']}")
check(table.get("buyed -> bought") == 2, f"buyed -> bought on 2 lines: {table}")
check(table.get("teached -> taught") == 1, f"teached -> taught: {table}")
check(r["edits"] and r["edits"][0]["edit"] == "buyed -> bought", "the most frequent edit comes first")
check(len(table) == 2, f"nothing else agreed and uncovered: {sorted(table)}")
check("+ the" not in table and "sleeped -> slept" not in table and r["one_source"] == 2,
      f"one source's edits aren't mined: one_source {r['one_source']}")
check(r["dropped_keeps_meaning"] == 1 and "- not much" not in table, "a fix that deletes words is dropped by keepsMeaning")
check(r["covered"] == 3 and "since -> for" not in table and "go -> goes" not in table,
      f"the code rules' since -> for, am -> have been and go -> goes are covered: {r['covered']}")
check("goed -> went" not in table, "a set named spoken.json is never mined")
check(all("market" not in ex for e in r["edits"] for ex in e["examples"]), "a line from spoken.json is left out")
check(r["answers"] == 5, f"5 answers read (the spoken.json part skipped, the upgrade answer read and passed over): {r['answers']}")
ex = next((e["examples"] for e in r["edits"] if e["edit"] == "buyed -> bought"), [])
check(len(ex) == 2 and all(" -> " in x for x in ex), f"two examples: {ex}")

rc, out = mine(A, B)
check(rc == 0 and "| 1 | buyed -> bought | 2 |" in out, "the table prints")
check("Candidates only" in out, "the table says nothing is merged")

# Refusals and SKIP.
for args, code, words in (((A, os.path.join(ROOT, "tests", "corrections", "fresh.json")), 2, "never mined"),
                          ((os.path.join(ROOT, "tests", "corrections", "spoken.json"), A), 2, "never mined"),
                          ((A,), 2, "can't agree with itself"), ((A, "/no/such.json"), 2, "no recording"),
                          ((A, "--brain", "gpt"), 2, "no brain gpt"), ((A, "--frob"), 2, "unknown option")):
    rc, out = mine(*args)
    check(rc == code and words in out, f"{args}: exit {code} with '{words}', got {rc} {out[-200:]!r}")
rc, out = mine("--brain", "basic", env={"SAYBOL_GGUF_DIR": "/nonexistent", "HOME": tempfile.gettempdir()})
check(rc == 77 and "SKIP" in out, f"--brain with no model is a SKIP: {rc}")
rc, out = mine("--help")
check(rc == 0 and "never merged" in out and "fresh.json" in out, "--help")

# The generated lines: none from the judged sets, the same every run, each a line with a mistake to fix.
lines = mine_rules.generated()
held = mine_rules.held_out_lines()
check(len(lines) >= 200 and len(set(lines)) == len(lines), f"{len(lines)} distinct generated lines")
check(not any(" ".join(mine_rules.words(x)) in held for x in lines), "no generated line is from fresh.json or spoken.json")
check(lines == mine_rules.generated(), "the generated lines are the same every run")
with tempfile.TemporaryDirectory() as d:
    rc, out = mine("--write-set", os.path.join(d, "mined.json"))
    items = json.load(open(os.path.join(d, "mined.json")))["items"] if rc == 0 else []
    check(len(items) == len(lines) and items[0]["id"] == 1 and all(i["context"] == "free" for i in items),
          "--write-set writes them as a set the harness reads")
check(mine_rules.edits("I am working here since two years.", "I have been working here for two years.")
      == ["am -> have been", "since -> for"], "word edits")
check(mine_rules.edits("She go to office.", "She goes to the office.") == ["go -> goes", "+ the"], "an insert")

print(f"{checks} checks, {len(failures)} failed")
if checks < MIN_CHECKS:
    sys.exit(f"FAIL: only {checks} checks ran, expected at least {MIN_CHECKS}")
sys.exit(1 if failures else 0)
