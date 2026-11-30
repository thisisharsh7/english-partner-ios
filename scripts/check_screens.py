#!/usr/bin/env python3
"""Asserts on scripts/screens.sh with no phone (known_good_references_for_agents.md R3): it parses, --help works,
its fixture names are Fixture.swift's, and against tests/calls/fake_devicectl.sh it saves one PNG per screen,
stops at once on an absent or locked phone, and refuses an unknown name.

    python3 scripts/check_screens.py
"""
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPT = os.path.join(ROOT, "scripts", "screens.sh")
FAKE = os.path.join(ROOT, "tests", "calls", "fake_devicectl.sh")
MIN_CHECKS = 20
failures, checks = [], 0


def check(ok, what):
    global checks
    checks += 1
    if not ok:
        failures.append(what)
        print("FAIL:", what)


def screens(*args, phone="ok", out=None):
    env = dict(os.environ, SAYBOL_DEVICECTL=FAKE, FAKE_PHONE=phone, SCREENS_WAIT="0", SCREENS_OUT=out or "/nonexistent")
    p = subprocess.run(["bash", SCRIPT, *args], env=env, capture_output=True, text=True, timeout=30)
    return p.returncode, p.stdout + p.stderr


# Fixture.swift's raw values, read here independently of the script's sed.
source = open(os.path.join(ROOT, "EnglishPartner", "Fixture.swift")).read()
enum = source[source.index("enum Fixture"):source.index("static let key")]
names = [raw or case for case, raw in re.findall(r'^    case (\w+)(?: = "([a-z-]+)")?', enum, re.M)]
check(len(names) == 10 and "start-returning" in names and "remembered" in names, f"Fixture.swift names: {names}")

check(subprocess.run(["bash", "-n", SCRIPT]).returncode == 0, "screens.sh parses")
rc, out = screens("--help", phone="absent")
check(rc == 0 and "scripts/screens.sh [--no-build]" in out, f"--help exits 0 with usage: {rc}")
check("saybolFixture" in out and "Exit:" in out, "--help says what it does and its exits")

rc, out = screens("--no-build", "nope")
check(rc == 2 and "no fixture nope" in out, f"an unknown name exits 2: {rc} {out!r}")
check(all(n in out for n in names), "the unknown-name message lists every fixture")
rc, _ = screens("--frobnicate")
check(rc == 2, f"an unknown option exits 2: {rc}")

with tempfile.TemporaryDirectory() as d:
    rc, out = screens("--no-build", out=d)
    saved = sorted(os.listdir(d))
    check(rc == 0, f"a reachable phone exits 0: {rc} {out[-300:]!r}")
    check(saved == sorted(f"{n}.png" for n in names), f"one PNG per fixture: {saved}")
    check(all(open(os.path.join(d, f), "rb").read(4) == b"\x89PNG" for f in saved), "the files are the screenshots")
    check(f"Saved {len(names)} screens" in out, "it says how many were saved")

with tempfile.TemporaryDirectory() as d:
    rc, _ = screens("--no-build", "recap-free", "coach-mic", out=d)
    check(rc == 0 and sorted(os.listdir(d)) == ["coach-mic.png", "recap-free.png"], "named screens only")

for phone, code, words in (("absent", 3, "isn't reachable"), ("locked", 4, "is locked"), ("launchfail", 4, "is locked")):
    with tempfile.TemporaryDirectory() as d:
        rc, out = screens("--no-build", phone=phone, out=d)
        check(rc == code, f"{phone}: exits {code}, got {rc}")
        check(words in out, f"{phone}: says the iPhone {words}")
        check(not os.listdir(d), f"{phone}: saves nothing")

print(f"{checks} checks, {len(failures)} failed")
if checks < MIN_CHECKS:
    sys.exit(f"FAIL: only {checks} checks ran, expected at least {MIN_CHECKS}")
sys.exit(1 if failures else 0)
