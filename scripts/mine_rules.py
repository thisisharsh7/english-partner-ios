#!/usr/bin/env python3
"""Offline rule mining for the recap (ai_once_replay_as_code.md R3; dev only, nothing here ships or edits a rule).

    python3 scripts/mine_rules.py [recording.json ...] [--brain basic|smarter|apple ...] [--top N] [--json]
    python3 scripts/mine_rules.py --write-set <file>     the generated lines, as a set the harness reads

Sources are recordings (tests/corrections/recorded/<brain>.json format 1, from scripts/record_recap.sh) and, where
a model is available, brains run now over generated lines (`--brain`: the corrections harness with --record over
`generated()`, into $TMPDIR; SKIP exit 77 when its GGUF isn't there). Each recorded answer is read the app's way
(SayBetter.numbered / listed, via scripts/mine_rules.swift), and per line every word edit a source made is kept when
at least two sources made the same edit on that line and the source's fix passes SayBetter.keepsMeaning. Edits the
code rules make today (SayBetter.ruleFix of the same line) count as covered. It prints the most frequent edits not
covered yet, with examples: candidates for a person to write as a rule (with a correct look-alike in
check_lessons.swift), never merged by this script.

Never over fresh.json or spoken.json: those sets judge the rules, so their lines (and any recording's lines that
come from them, e.g. sample_spoken.json) are left out, and the sets are refused as input.
Exit: 0 printed, 2 bad input, 77 SKIP (no source could run). Checked by scripts/check_mine_rules.py on
tests/mine_rules/.
"""
import difflib
import json
import os
import re
import subprocess
import sys
import tempfile
from collections import Counter, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORRECTIONS = os.path.join(ROOT, "tests", "corrections")
HELD_OUT = ("fresh.json", "spoken.json")  # judged sets: never mined
APP = ["EnglishPartner/Lesson.swift", "EnglishPartner/Persona.swift", "EnglishPartner/Brain.swift",
       "EnglishPartner/Variety.swift", "EnglishPartner/Safety.swift"]
TMP = os.environ.get("TMPDIR", "/tmp").rstrip("/")


def words(text):
    return re.findall(r"[a-z0-9']+", text.lower().replace("’", "'"))


def held_out_lines():
    out = set()
    for name in HELD_OUT:
        with open(os.path.join(CORRECTIONS, name)) as f:
            out |= {" ".join(words(it["text"])) for it in json.load(f)["items"]}
    return out


# Generated learner lines: one common mistake each, from templates (never from the judged sets).
SUBJECTS = ["I", "We", "My friend", "My brother", "They"]
PASTS = [("buyed", "some vegetables"), ("sleeped", "the whole afternoon"), ("goed", "to the market"),
         ("eated", "dinner at home"), ("catched", "the last bus"), ("teached", "the kids"), ("runned", "to the station"),
         ("maked", "tea for everyone"), ("thinked", "about it"), ("bringed", "my laptop"), ("feeled", "very tired"),
         ("meeted", "my old friends"), ("spended", "all the money"), ("writed", "a long email"), ("leaved", "early")]
WHEN = ["Yesterday", "Last week", "On Sunday"]
THIRD = [("My manager", "check", "every report"), ("She", "go", "to office by bus"), ("He", "work", "from home on Fridays"),
         ("My sister", "teach", "maths at a school"), ("The shop", "open", "at nine"), ("My father", "watch", "the news at night")]
SINCE = [("I am working", "here"), ("We are living", "in Pune"), ("She is learning", "English"), ("I am waiting", "for the bus")]
COUNTS = [("two", "brother"), ("three", "friend"), ("five", "year"), ("two", "child"), ("four", "people in my team, and two manager")]


def generated():
    lines = [f"{w} {s.lower() if s != 'I' else s} {p} {o}." for w in WHEN for s in SUBJECTS for p, o in PASTS]
    lines += [f"{s} {v} {o}." for s, v, o in THIRD]
    lines += [f"{s} {o} since {n} {u}." for s, o in SINCE for n, u in (("two", "years"), ("six", "months"))]
    lines += [f"I have {n} {noun}." for n, noun in COUNTS]
    lines += [f"He don't like {x}." for x in ("spicy food", "long meetings")]
    lines += [f"I am agree with {x}." for x in ("you", "my manager")]
    held = held_out_lines()
    return [line for line in dict.fromkeys(lines) if " ".join(words(line)) not in held]


def write_set(path, lines):
    items = [{"id": i + 1, "context": "free", "text": line, "label": "correct", "type": "mined"} for i, line in enumerate(lines)]
    with open(path, "w") as f:
        json.dump({"about": "Generated lines for scripts/mine_rules.py (not a labelled set).", "items": items}, f, indent=1)


def helper():
    """The Swift reader (scripts/mine_rules.swift), rebuilt in $TMPDIR when a source is newer."""
    exe = f"{TMP}/mine_rules_helper"
    sources = [os.path.join(ROOT, p) for p in APP + ["scripts/mine_rules.swift"]]
    if not os.path.exists(exe) or os.path.getmtime(exe) < max(map(os.path.getmtime, sources)):
        p = subprocess.run(["xcrun", "swiftc", "-parse-as-library", "-enable-bare-slash-regex", "-o", exe, *sources],
                           capture_output=True, text=True)
        if p.returncode:
            sys.exit(f"mine_rules: couldn't build the reader:\n{p.stderr[-1500:]}")
    return exe


def read(recording, exe):
    """(brain, [{said, better, keeps, ruled}]) for one recording, lines of the judged sets left out."""
    with open(recording) as f:
        rec = json.load(f)
    if rec.get("format") != 1 or not isinstance(rec.get("sets"), dict):
        sys.exit(f"mine_rules: {recording} isn't a format 1 recording")
    answers = [{"ask": a["ask"], "answer": a["answer"], "path": rec.get("path", "text")}
               for name, part in sorted(rec["sets"].items()) if name not in HELD_OUT for a in part["answers"]]
    p = subprocess.run([exe], input=json.dumps(answers), capture_output=True, text=True)
    if p.returncode:
        sys.exit(f"mine_rules: couldn't read {recording}: {p.stderr.strip()}")
    held = held_out_lines()
    pairs = [x for x in json.loads(p.stdout) if " ".join(words(x["said"])) not in held]
    return rec.get("brain") or os.path.basename(recording), pairs, len(answers)


def edits(said, better):
    """Word edits from one line to another: "buyed -> bought", "+ the", "- very"."""
    a, b = words(said), words(better)
    out = []
    for op, i1, i2, j1, j2 in difflib.SequenceMatcher(a=a, b=b, autojunk=False).get_opcodes():
        if op == "replace":
            out.append(f"{' '.join(a[i1:i2])} -> {' '.join(b[j1:j2])}")
        elif op == "insert":
            out.append(f"+ {' '.join(b[j1:j2])}")
        elif op == "delete":
            out.append(f"- {' '.join(a[i1:i2])}")
    return out


def record(brain, lines):
    """A recording of `brain` answering the generated lines now, in $TMPDIR (None: no model here)."""
    fw = "vendor/llama.xcframework/macos-arm64_x86_64"
    dirs = [d for d in (os.environ.get("SAYBOL_GGUF_DIR"), os.path.expanduser("~/laya_models")) if d and os.path.isdir(d)]
    gguf = next((d for d in dirs if any(n.startswith("qwen3-") and n.endswith(".gguf") for n in os.listdir(d))), None)
    model, flags = {"apple": ("apple", []), "basic": (f"{gguf}/qwen3-1.7b-q4_k_m.gguf", ["--thinking"]),
                    "smarter": (f"{gguf}/qwen3-4b-instruct-2507-q4_k_m.gguf", [])}[brain]
    if brain != "apple" and (gguf is None or not os.path.exists(model)):
        print(f"SKIP {brain}: no GGUF (set SAYBOL_GGUF_DIR)", file=sys.stderr)
        return None
    work = tempfile.mkdtemp(prefix="mine_rules-")
    set_path, out = os.path.join(work, "mined.json"), os.path.join(work, f"{brain}.json")
    write_set(set_path, lines)
    exe = os.path.join(work, "harness")
    build = ["xcrun", "swiftc", "-swift-version", "5", "-O", "-enable-bare-slash-regex", "-parse-as-library", "-F", fw,
             "-framework", "llama", "-Xlinker", "-rpath", "-Xlinker", os.path.join(ROOT, fw), "-o", exe,
             *APP, "EnglishPartner/LessonJudge.swift", "EnglishPartner/LlamaBrain.swift", "tests/corrections/main.swift"]
    if subprocess.run(build, cwd=ROOT).returncode:
        sys.exit("mine_rules: the corrections harness didn't build")
    subprocess.run([exe, set_path, model, *flags, "--record", out], cwd=ROOT, stdout=subprocess.DEVNULL)
    return out if os.path.exists(out) else None


def mine(recordings):
    """The summary and the edit table from the sources' recordings."""
    exe = helper()
    sources, per_line = [], defaultdict(lambda: defaultdict(dict))  # line -> edit -> source -> (better, keeps)
    ruled, counts = {}, Counter()
    for path in recordings:
        brain, pairs, asked = read(path, exe)
        name = brain if brain not in sources else f"{brain} ({os.path.basename(path)})"
        sources.append(name)
        counts["answers"] += asked
        for x in pairs:
            ruled[x["said"]] = x["ruled"]
            for e in edits(x["said"], x["better"]):
                per_line[x["said"]][e][name] = (x["better"], x["keeps"])
    table, examples = Counter(), defaultdict(list)
    covered, dropped, single = Counter(), Counter(), 0
    for said, by_edit in per_line.items():
        rule_edits = set(edits(said, ruled[said])) if ruled.get(said) else set()
        for e, by_source in by_edit.items():
            if len(by_source) < 2:
                single += 1
                continue
            if e in rule_edits:
                covered[e] += 1
                continue
            if not all(keeps for _, keeps in by_source.values()):
                dropped[e] += 1
                continue
            table[e] += 1
            better = next(iter(by_source.values()))[0]
            if len(examples[e]) < 2:
                examples[e].append(f"{said} -> {better}")
    return {"sources": sources, "answers": counts["answers"], "lines": len(per_line), "agreed": sum(table.values()),
            "one_source": single, "dropped_keeps_meaning": sum(dropped.values()), "covered": sum(covered.values()),
            "edits": [{"edit": e, "lines": n, "examples": examples[e]} for e, n in sorted(table.items(), key=lambda t: (-t[1], t[0]))]}


def main():
    args = sys.argv[1:]
    if "-h" in args or "--help" in args:
        print(__doc__.strip())
        return 0
    if "--write-set" in args:
        i = args.index("--write-set")
        if i + 1 >= len(args):
            print("usage: --write-set <file>", file=sys.stderr)
            return 2
        write_set(args[i + 1], generated())
        print(f"{len(generated())} generated lines in {args[i + 1]}")
        return 0
    top, as_json, brains, recordings = 15, False, [], []
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--json":
            as_json = True
        elif a in ("--top", "--brain") and i + 1 < len(args):
            i += 1
            if a == "--top":
                top = int(args[i])
            elif args[i] in ("apple", "basic", "smarter"):
                brains.append(args[i])
            else:
                print(f"mine_rules: no brain {args[i]} (apple, basic or smarter)", file=sys.stderr)
                return 2
        elif a.startswith("-"):
            print(f"mine_rules: unknown option {a}", file=sys.stderr)
            return 2
        elif os.path.basename(a) in HELD_OUT:
            print(f"mine_rules: {a} judges the rules and is never mined (use generated lines or the other sets)", file=sys.stderr)
            return 2
        elif not os.path.isfile(a):
            print(f"mine_rules: no recording at {a}", file=sys.stderr)
            return 2
        else:
            recordings.append(a)
        i += 1
    for brain in brains:
        out = record(brain, generated())
        if out:
            recordings.append(out)
    if not recordings:
        print("SKIP: no source could run (give recordings, or --brain with its model here)")
        return 77
    if len(recordings) < 2:
        print("mine_rules: one source can't agree with itself; give two or more", file=sys.stderr)
        return 2
    r = mine(recordings)
    if as_json:
        print(json.dumps(r, indent=1))
        return 0
    print(f"sources: {', '.join(r['sources'])}; {r['answers']} answers, {r['lines']} lines changed by a source")
    print(f"edits two sources agree on: {r['agreed']} not covered by the code rules, {r['covered']} covered, "
          f"{r['dropped_keeps_meaning']} dropped by keepsMeaning; {r['one_source']} made by one source only")
    print("\n| # | edit | lines | example |\n|---|---|---|---|")
    for n, e in enumerate(r["edits"][:top], 1):
        print(f"| {n} | {e['edit']} | {e['lines']} | {' / '.join(e['examples'])} |")
    print("\nCandidates only: write a rule by hand (a fix and a correct look-alike in check_lessons.swift) and judge it on "
          "fresh and spoken with scripts/eval_all.sh before and after.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
