#!/usr/bin/env python3
"""Draft a lesson's question bank (ai_once_replay_as_code.md R2), dev only. Nothing is written to lessons.json:
the owner writes or approves every question, so drafts go to stdout and generated questions are never committed.

    python3 scripts/make_bank.py <lesson id> [--count N] [--brain basic|smarter] [--answer FILE] [--template]

With a brain (Smarter by default; its GGUF from $SAYBOL_GGUF_DIR or ~/laya_models) it asks for N questions in the
lesson's role (scripts/make_bank_ask.swift, LlamaBrain.answer, built in $TMPDIR), or reads a saved answer in the
same format with --answer FILE (a model's or a dev session's). Each draft is checked the app's way
(Lesson.bankProblems through scripts/make_bank.swift, plus Brain.unsafe) and printed as lessons.json `questions`
JSON with its problems listed beside it; a draft with problems is only there to be fixed by hand. With no brain
here, or --template, it prints an empty template for the lesson's goals instead. Exit 0 drafts or a template
printed, 1 the model gave nothing readable, 2 bad arguments or an unknown lesson.
Format asked for, one block per question:
    Q: <her question>   Simpler: <the same, shorter>   Hint: <first person>   Hint: <first person>
    Goal: <goal id>     Keywords: <group>; <group>  (a group's words joined with +)
"""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LESSONS = os.path.join(ROOT, "EnglishPartner", "Lessons", "lessons.json")
TMP = os.environ.get("TMPDIR", "/tmp").rstrip("/")
CHECK_SOURCES = ["EnglishPartner/Lesson.swift", "EnglishPartner/Persona.swift", "EnglishPartner/Brain.swift",
                 "EnglishPartner/Variety.swift", "EnglishPartner/Safety.swift", "scripts/make_bank.swift"]
ASK_SOURCES = ["EnglishPartner/Lesson.swift", "EnglishPartner/LlamaBrain.swift", "EnglishPartner/Persona.swift",
               "EnglishPartner/Brain.swift", "EnglishPartner/Variety.swift", "EnglishPartner/Safety.swift",
               "scripts/make_bank_ask.swift"]
FRAMEWORK = "vendor/llama.xcframework/macos-arm64_x86_64"
MODELS = {"basic": "qwen3-1.7b-q4_k_m.gguf", "smarter": "qwen3-4b-instruct-2507-q4_k_m.gguf"}
FIELDS = {"q": "question", "simpler": "simpler", "hint": "hints", "goal": "goal", "keywords": "keywords"}


def lesson(lesson_id):
    with open(LESSONS) as f:
        return next((x for x in json.load(f)["lessons"] if x["id"] == lesson_id), None)


def prompt(les, count):
    """(system, user) asking for `count` questions she asks in the lesson's role."""
    goals = "\n".join(f"- {g['id']}: {g['text']}" for g in les["goals"])
    system = ("You write practice material for an English speaking lesson. Follow the format exactly and write "
              "nothing else.")
    user = (f"Scene: {les['role']['scene']} You play {les['role']['character']}; the learner plays "
            f"{les['role']['learner']}. Level {les['level']}.\nThe learner's goals:\n{goals}\n\n"
            f"Write {count} different questions you ask in this scene, each leading the learner to one goal. "
            "For each, one block:\nQ: your question\nSimpler: the same question in fewer, easier words\n"
            "Hint: something the learner could answer, in the first person, at most 10 words\n"
            "Hint: another answer with a small detail, in the first person, at most 10 words\n"
            "Goal: the goal id it leads to\nKeywords: words from the hints that show the goal, groups separated by ;\n"
            "No quotes, brackets or names of real people. Leave a blank line between blocks.")
    return system, user


def parse(text):
    """Draft questions from a model's answer in the block format; blocks missing a field are left out."""
    drafts, cur = [], {}
    for raw in text.replace("\r", "").split("\n") + [""]:
        m = re.match(r"^\s*(?:\d+[.)]\s*)?(Q|Simpler|Hint|Goal|Keywords)\s*:\s*(.*)$", raw, re.I)
        if m and m.group(1).lower() == "q" and cur:
            drafts.append(cur)
            cur = {}
        if m:
            key, value = FIELDS[m.group(1).lower()], m.group(2).strip()
            if key == "hints":
                cur.setdefault("hints", []).append(value)
            elif key == "keywords":
                cur["keywords"] = [[w.strip().lower() for w in g.split("+") if w.strip()] for g in value.split(";") if g.strip()]
            else:
                cur[key] = value
    if cur:
        drafts.append(cur)
    need = ("question", "simpler", "hints", "goal", "keywords")
    return [{k: d[k] for k in need} for d in drafts if all(k in d for k in need)]


def build(sources, name, extra=()):
    exe = os.path.join(TMP, name)
    subprocess.run(["xcrun", "swiftc", "-swift-version", "5", "-enable-bare-slash-regex", "-parse-as-library", *extra,
                    "-o", exe, *sources], cwd=ROOT, check=True)
    return exe


def problems(lesson_id, drafts):
    """Per draft, what Lesson.bankProblems (and Brain.unsafe) find wrong with it."""
    exe = build(CHECK_SOURCES, "make_bank")
    p = subprocess.run([exe, LESSONS, lesson_id], input=json.dumps(drafts), capture_output=True, text=True, check=True)
    return json.loads(p.stdout)


def gguf(brain):
    for d in (os.environ.get("SAYBOL_GGUF_DIR"), os.path.expanduser("~/laya_models")):
        if d and os.path.exists(os.path.join(d, MODELS[brain])) and os.path.isdir(os.path.join(ROOT, FRAMEWORK)):
            return os.path.join(d, MODELS[brain])
    return None


def ask(model, system, user):
    exe = build(ASK_SOURCES, "make_bank_ask", ["-F", FRAMEWORK, "-framework", "llama", "-Xlinker", "-rpath", "-Xlinker",
                                               os.path.join(ROOT, FRAMEWORK)])
    p = subprocess.run([exe, model, "900"], input=json.dumps({"system": system, "user": user}), capture_output=True,
                       text=True, check=True)
    return p.stdout


def template(les):
    return {"id": les["id"], "questions": [{"question": "", "simpler": "", "hints": ["", ""], "goal": g["id"],
                                             "keywords": [[]]} for g in les["goals"]]}


def main(args):
    if not args or args[0].startswith("-"):
        print(__doc__)
        return 2
    les = lesson(args[0])
    if les is None:
        print(f"make_bank: no lesson {args[0]}", file=sys.stderr)
        return 2
    count = int(args[args.index("--count") + 1]) if "--count" in args else 15
    brain = args[args.index("--brain") + 1] if "--brain" in args else "smarter"
    if brain not in MODELS:
        print(f"make_bank: --brain is basic or smarter, not {brain}", file=sys.stderr)
        return 2
    if "--answer" in args:
        with open(args[args.index("--answer") + 1]) as f:
            text = f.read()
    else:
        model = None if "--template" in args else gguf(brain)
        if model is None:
            print(f"# No {brain} brain here (or --template): a template for {les['id']} to fill in by hand. "
                  "Paste finished questions into lessons.json yourself; schema 2.", file=sys.stderr)
            print(json.dumps(template(les), indent=2))
            return 0
        text = ask(model, *prompt(les, count))
    drafts = parse(text)
    if not drafts:
        print("make_bank: no readable question in the answer", file=sys.stderr)
        return 1
    found = problems(les["id"], drafts)
    print(f"# {len(drafts)} drafts for {les['id']}, {sum(1 for p in found if not p)} with no problem. Drafts only: "
          "edit, keep the ones you approve and paste them into lessons.json yourself.", file=sys.stderr)
    print(json.dumps({"id": les["id"], "questions": [{**d, "problems": p} for d, p in zip(drafts, found)]}, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
