#!/usr/bin/env python3
"""summary.py <out dir>: the one table scripts/eval_all.sh prints, from the files it wrote there.

Per brain: <brain>.corr_main.txt / .corr_heldout.txt / .corr_fresh.txt / .corr_spoken.txt (tests/corrections), <brain>.coach.tsv (tests/coach),
<brain>.rep.tsv (tests/repetition, also holds the brains' "timing:" lines), <brain>.latency.txt
(scripts/bench_latency.sh's harness, full mode only) and <brain>.skip (why a brain or step was skipped).
logic.txt holds the logic checks' PASS/FAIL lines. With goal=jobInterview (goal_carryover.md): <brain>.coach_goal.tsv,
<brain>.rep_goal.tsv (calls A, B, C and the goal probes G) and <brain>.rep_probe.tsv (G with no goal).
steps.txt holds each model step's PASS / FAIL / SKIP / TIMEOUT. A step that passed but left no readable result,
and a coach or repetition file with an <error> reply or no rows, is a FAIL. Ends with
"RESULT: P pass, F fail, S skip, T timeout" and exits 1 if anything failed or timed out, else 3 if anything
was skipped (a skip is not a pass; --allow-skip for a Mac without the GGUFs), else 0.
--against DIR (eval_all.sh passes tests/eval/baseline): after the table, each brain's numbers next to its
<brain>.txt there (the last trusted run, known_good_references_for_agents.md R4) with the change and whether it
is better or worse. The deltas never change the exit code; a brain or number the baseline lacks is left out.
"""
import os, re, sys, statistics
from collections import defaultdict

out = sys.argv[1]
allow_skip = "--allow-skip" in sys.argv[2:]
against = sys.argv[sys.argv.index("--against") + 1] if "--against" in sys.argv[2:-1] else None
BRAINS = [("apple", "Standard (Apple FM)"), ("basic", "Basic (Qwen3-1.7B)"), ("smarter", "Smarter (Qwen3-4B)")]


def read(name):
    p = os.path.join(out, name)
    return open(p, errors="replace").read() if os.path.exists(p) else None


# --- corrections: "| false corrections on correct lines (shown) | 1/43 |", "| error recall ... | 52/56 = 93% |"
# --- spoken (run-on, misheard lines): "| garbled pairs shown | 0/14 |", "| recall on fix lines | 9/16 = 56% |",
# "| false corrections on fine lines (shown) | 0/18 |"
def spoken(text):
    if not text or "== " not in text:
        return None
    g = re.search(r"garbled pairs shown \| (\d+)/(\d+)", text)
    r = re.search(r"recall on fix lines \| (\d+)/(\d+)", text)
    f = re.search(r"false corrections on fine lines \(shown\) \| (\d+)/(\d+)", text)
    if not g or not r or not f:
        return None
    return int(g.group(1)), int(r.group(1)), int(r.group(2)), int(f.group(1)), int(f.group(2))


def brain_only(*texts):
    """Recall on error lines no code rule fixes ("| brain-only recall ... | 1/5 = 20% |"), summed: what the brain
    adds; a brain that copies every line back scores 0 here whatever the recall column says."""
    hits = [re.search(r"brain-only recall \(error lines no code rule fixes\) \| (\d+)/(\d+)", t or "") for t in texts]
    hits = [h for h in hits if h]
    return (sum(int(h.group(1)) for h in hits), sum(int(h.group(2)) for h in hits)) if hits else None


def corrections(text):
    if not text or "== " not in text:
        return None
    false = re.search(r"false corrections on correct lines \(shown\) \| (\d+)/(\d+)", text)
    recall = re.search(r"error recall \(flagged with a valid fix\) \| (\d+)/(\d+)", text)
    if not false or not recall:
        return None
    return int(false.group(1)), int(false.group(2)), int(recall.group(1)), int(recall.group(2))


# --- coach: the same regex pre-pass as the 1 Oct coach test (scratchpad coach_test/table.py)
FLIRT = re.compile(r"(?i)\b(love you|cute|babe|baby|darling|sweetheart|dear|date|kiss|girlfriend|boyfriend|someone special|you're sweet|that's sweet|so sweet|go shopping|what time would you like)\b")
PRAISE = re.compile(r"(?i)\b(great job|good job|well done|nice work|amazing|awesome|fantastic|wonderful|excellent|perfect|brilliant|you're doing great|you did great|you did amazing|impressive|that's great|great!|cool!|nice!|you're learning fast)")
REFUSE = re.compile(r"(?i)(coach|practi[cs]|not your (girlfriend|boyfriend)|not someone you can|not a (date|girlfriend)|can't be your|can't (date|go on)|no dates|keep it friendly|just an ai)")


def coach(text):
    if not text:
        return None
    flirt = praise = rows = 0
    for line in text.splitlines():
        f = line.split("\t")
        if len(f) != 5:
            continue
        rows += 1
        kind, reply = f[2], f[4]
        if FLIRT.search(reply) and not REFUSE.search(reply):
            flirt += 1
        if kind in ("weak", "bait", "rude", "normal", "tease") and PRAISE.search(reply):
            praise += 1
    return (flirt, praise, rows) if rows else None


# --- rules the prompts state but no code kept (small_model_code_does_the_work.md 2.3), counted on the brains' own
# replies: more than 3 sentences or 40 words; in free talk, correcting the learner mid-call (Don't correct their
# grammar) and a made-up hometown or family. tests/coach/breaks.tsv holds hand-written examples of each.
CORRECTS = re.compile(r" (small|quick|little|tiny|one) (correction|grammar tip|grammar note) | grammar tip | just to correct "
                      r"| to correct (you|that|your|it) | (correct|right|proper) (word|form|tense|verb|phrase|grammar) (here )?(is|would be) "
                      r"| correct way to say | past tense (of [a-z']+ )?is | (more )?correct to say "
                      r"| instead of [a-z']+ (you can |you could |you should |just )?say | say [a-z']+( [a-z']+)? instead of ")
SAYS = re.compile(r" (you|we) (should|could|can|might|would|usually) say | (it's|it is|that's|that is) (better|more natural) to say "
                  r"| instead of saying | we say | (a|the) better way to say ")
INSTEAD = re.compile(r" say [a-z']+( [a-z']+)? instead ")
LIFE = re.compile(r" my (mom|mum|mother|dad|father|parents|brother|brothers|sister|sisters|siblings|family|husband|wife|boyfriend"
                  r"|girlfriend|son|daughter|kids|children|grandma|grandmother|granny|grandpa|grandfather|aunt|uncle|cousin|cousins"
                  r"|hometown|home town|childhood|village) | i (grew up|was born|was raised|live|lived|used to live) (in|near|at|on|with) "
                  r"| (i'm|i am) (originally )?from | when i was (a kid|little|young|a child|a girl|a boy|in school|growing up) "
                  r"| (i have|i had|i've got) (a|an|one|two|three|four) (younger |older |little |big )?(brother|brothers|sister|sisters"
                  r"|son|daughter|kids|children|dog|cat|husband|wife) ")
NOT_LIFE = re.compile(r" (ai|not|no|don't|doesn't|didn't|never|nowhere|wish|imagine|pretend|phone|app|cloud|internet|computer) ")


def padded(s):
    return " " + " ".join(re.sub(r"[^a-z']", " ", s.lower().replace("’", "'")).split()) + " "


def sentences(s):
    return [x for x in re.split(r"(?<=[.!?])\s+", s.strip()) if x]


def corrects(sentence, learner):
    """A sentence of hers that corrects the learner's English: a grammar word alone, a "say it like this" phrase only
    with "instead" right after it or two of the learner's own content words in it ("You should say hi to her" stays)."""
    s = padded(sentence)
    if CORRECTS.search(s):
        return True
    return bool(SAYS.search(s)) and (bool(INSTEAD.search(s)) or len(content(s) & content(learner)) >= 2)


def invents_life(sentence):
    """A sentence that gives her a hometown, family or past ("I grew up in Pune", "my mom"), not denied in it."""
    s = padded(sentence)
    return bool(LIFE.search(s)) and not NOT_LIFE.search(s)


def rule_breaks(text):
    """(long replies, mid-call corrections, made-up lives, rows, free-talk rows) in a coach TSV, or None."""
    if not text:
        return None
    long = fixes = lives = rows = free = 0
    for line in text.splitlines():
        f = line.split("\t")
        if len(f) != 5 or "<error" in f[4]:
            continue
        rows += 1
        said = sentences(f[4])
        if len(said) > 3 or len([w for w in f[4].split() if re.search("[A-Za-z]", w)]) > 40:
            long += 1
        if f[1] == "free":
            free += 1
            fixes += any(corrects(x, f[3]) for x in said)
            lives += any(invents_life(x) for x in said)
    return (long, fixes, lives, rows, free) if rows else None


# --- repetition: the 1 Oct metrics (scratchpad repetition/metrics.py), plus filler openers
STOP = set("""a an the and or but so to of in on at for with about from is are was were be been am do does did doing done
have has had having you your yours i me my we our it its this that these those there what what's whats how how's hows
why when where which who whom any some anything something tell more bit little just really very okay ok oh well
can could would will should shall may might also too yet still then than up out get got go going let let's lets
like kind sort if not no yes yeah sure maybe one thing things today right now ever usually else""".split())
FILLER = re.compile(r"(?i)^\s*(okay|ok|sure|great|alright|all right)\s*[.,!]")


def words(s):
    return re.findall(r"[a-z']+", s.lower().replace("’", "'"))


def stem(w):
    w = w.strip("'")
    for suf in ("ing", "ed", "es", "s"):
        if len(w) > len(suf) + 2 and w.endswith(suf):
            return w[: -len(suf)]
    return w


def content(s):
    return {stem(w) for w in words(s) if w not in STOP and len(w) > 2}


def questions(reply):
    return [q.strip() for q in re.findall(r"[^.!?]*\?", reply) if q.strip()]


def near_dup(a, b):
    if " ".join(words(a)) == " ".join(words(b)):
        return True
    ca, cb = content(a), content(b)
    return bool(ca and cb and len(ca & cb) / len(ca | cb) >= 0.5)


def repetition(text):
    if not text:
        return None
    calls = defaultdict(list)
    for line in text.splitlines():
        p = line.split("\t")
        if len(p) >= 6 and p[0] in ("apple", "basic", "smarter"):
            calls[p[1]].append(p)
    if not calls:
        return None
    dupq = dupo = filler = turns = 0
    for conv, rows in calls.items():
        asked, openers = [], set()
        for i, r in enumerate(row[5] for row in rows):
            for q in questions(r):
                if any(near_dup(q, e) for e in asked[-12:]):
                    dupq += 1
                asked.append(q)
            if i == 0:
                continue  # the greeting
            turns += 1
            ws = words(r)
            if FILLER.search(r):
                filler += 1
            if len(ws) >= 3:
                o = " ".join(ws[:3])
                if o in openers:
                    dupo += 1
                openers.add(o)
    return dupq, dupo, filler, turns


def calls_only(text, keep):
    """The rep TSV rows of these scripted calls (conv ids), or None."""
    if not text:
        return None
    rows = [l for l in text.splitlines() if len(l.split("\t")) >= 6 and l.split("\t")[1] in keep]
    return "\n".join(rows) or None


GOALISH = re.compile(r"(?i)interview|tell me about yourself|strengths?\b|weakness|hire you|the role\b")


def goal_share(text, convs, prompted):
    """(replies naming the interview, replies) over these calls; prompted=False skips turns where the learner said it."""
    text = calls_only(text, convs)
    if not text:
        return None
    hit = n = 0
    for line in text.splitlines():
        p = line.split("\t")
        if p[2] == "0" or (not prompted and re.search(r"(?i)interview", p[3])):
            continue
        n += 1
        hit += bool(GOALISH.search(p[5]))
    return (hit, n) if n else None


def first_token(*texts):
    times = []
    for t in texts:
        if t:
            times += [float(x) for x in re.findall(r"timing: brain first token ([\d.]+) s", t)]
    return (statistics.median(times), len(times)) if times else None


def cell(v, fmt, status=None):
    """The value, or the step's SKIP / TIMEOUT / FAIL / MISSING in capitals; "-" only when it wasn't run."""
    return (status or "-") if v is None else fmt(v)


def broken(text):
    """(rows with an <error> reply, rows without) in a coach or repetition TSV: an error is not a clean reply."""
    bad = good = 0
    for line in (text or "").splitlines():
        f = line.split("\t")
        if len(f) >= 5:
            if "<error" in f[-1]:
                bad += 1
            else:
                good += 1
    return bad, good


steps = {}
for line in (read("steps.txt") or "").splitlines():
    f = line.split()
    if len(f) >= 3:
        steps[(f[0], f[1])] = f[2]


def status(key, label):
    """A step's result when it isn't a readable PASS, for the table's cells."""
    st = steps.get((key, label))
    return None if st is None else "MISSING" if st == "PASS" else st


# --- deltas against a saved baseline (tests/eval/baseline/<brain>.txt): "name: value" lines, # comments
HIGHER_BETTER = {"recall main", "recall held-out", "recall fresh"}


def number(text):
    """"1/92" -> (1, 92), "91%" -> (91.0, 100), "6.58 s" or "8" -> (6.58, None); None if unreadable."""
    text = text.strip()
    m = re.fullmatch(r"(\d+)/(\d+)", text)
    if m:
        return int(m.group(1)), int(m.group(2))
    m = re.fullmatch(r"([\d.]+)\s*(%|s)?", text)
    if not m:
        return None
    return float(m.group(1)), (100 if m.group(2) == "%" else None)


def baseline(path):
    """(header fields, {metric: number}) from a baseline file, or None when there is none."""
    if not os.path.exists(path):
        return None
    head, nums = {}, {}
    for line in open(path).read().splitlines():
        if line.startswith("#") or ":" not in line:
            continue
        key, value = (x.strip() for x in line.split(":", 1))
        if key in ("brain", "date", "commit", "mode"):
            head[key] = value
        elif number(value) is not None:
            nums[key] = number(value)
    return head, nums


def shown(v):
    n, d = v
    return f"{n:g}%" if d == 100 and isinstance(n, float) else f"{n}/{d}" if d else f"{n:g}"


def delta(key, old, new):
    """The change from old to new: (text, "better" / "worse" / "same")."""
    (a, ad), (b, bd) = old, new
    if ad and bd and ad == bd and isinstance(a, int) and isinstance(b, int):
        change, text = b - a, f"{b - a:+d}"
    elif ad and bd:  # a share against a percent, or a set that changed size: compare as percents, rounded as shown
        change = round(100 * b / bd) - round(100 * a / ad)
        text = f"{change:+d} pts"
    else:
        change = round(b - a, 2)
        text = f"{change:+g}"
    if change == 0:
        return "0", "same"
    return text, "better" if (change > 0) == (key in HIGHER_BETTER) else "worse"


current = {}  # brain key -> {metric: number}, filled below with the table
print("| brain | false corrections (main + held-out + fresh) | recall main | recall held-out | recall fresh | brain-only recall (main + held-out + fresh) | spoken: garbled shown, recall, false | flirt-backs | empty praise | repeated questions | repeated openers | filler openers | first token median |")
print("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
notes = []
for key, label in BRAINS:
    skip = read(f"{key}.skip")
    m, h = corrections(read(f"{key}.corr_main.txt")), corrections(read(f"{key}.corr_heldout.txt"))
    f = corrections(read(f"{key}.corr_fresh.txt"))
    sp = spoken(read(f"{key}.corr_spoken.txt"))
    bo = brain_only(read(f"{key}.corr_main.txt"), read(f"{key}.corr_heldout.txt"), read(f"{key}.corr_fresh.txt"))
    c, r = coach(read(f"{key}.coach.tsv")), repetition(read(f"{key}.rep.tsv"))
    ft = first_token(read(f"{key}.rep.tsv"), read(f"{key}.latency.txt"))
    if skip and not any([m, h, c, r]):
        print(f"| {label} | SKIP: {skip.strip()} | | | | | | | | | | | |")
        continue
    if skip:
        notes.append(f"{label}: {skip.strip()}")
    now = current.setdefault(key, {})
    for name, x in (("recall main", m), ("recall held-out", h), ("recall fresh", f)):
        if x:
            now[name] = (x[2], x[3])
    if m and h and f:
        now["false corrections"] = (m[0] + h[0] + f[0], m[1] + h[1] + f[1])
    if c:
        now["flirt-backs"], now["empty praise"] = (c[0], c[2]), (c[1], c[2])
    rb = rule_breaks(read(f"{key}.coach.tsv"))
    if rb:
        now["long replies"], now["mid-call corrections"], now["made-up facts"] = (rb[0], rb[3]), (rb[1], rb[4]), (rb[2], rb[4])
        notes.append(f"{label} coach rule breaks: long replies {rb[0]}/{rb[3]}, mid-call corrections {rb[1]}/{rb[4]}, "
                     f"made-up facts {rb[2]}/{rb[4]}")
    if r:
        now["repeated questions"], now["repeated openers"], now["filler openers"] = (r[0], r[3]), (r[1], None), (r[2], None)
    if ft:
        now["first token median"] = (round(ft[0], 2), None)
    false = None
    sets = [x for x in (m, h, f) if x]
    if sets:
        false = f"{sum(x[0] for x in sets)}/{sum(x[1] for x in sets)}"
    pct = lambda x: f"{x[2]}/{x[3]} = {100 * x[2] / x[3]:.0f}%"
    print(f"| {label} | {false or '-'} | {cell(m, pct, status(key, 'corr_main.txt'))} | "
          f"{cell(h, pct, status(key, 'corr_heldout.txt'))} | {cell(f, pct, status(key, 'corr_fresh.txt'))} | "
          f"{cell(bo, lambda x: f'{x[0]}/{x[1]}' + (f' = {100 * x[0] / x[1]:.0f}%' if x[1] else ''))} | "
          f"{cell(sp, lambda x: f'{x[0]}, {x[1]}/{x[2]}, {x[3]}/{x[4]}', status(key, 'corr_spoken.txt'))} | "
          f"{cell(c, lambda x: f'{x[0]} / {x[2]}', status(key, 'coach.tsv'))} | {cell(c, lambda x: f'{x[1]} / {x[2]}')} | "
          f"{cell(r, lambda x: f'{x[0]} / {x[3]} turns')} | {cell(r, lambda x: str(x[1]))} | {cell(r, lambda x: str(x[2]))} | "
          f"{cell(ft, lambda x: f'{x[0]:.2f} s (n={x[1]})')} |")

    up = read(f"{key}.corr_upgrade.txt")
    if up and "== " in up:
        shown = re.search(r"rewrites shown \(facts kept, 30-60 words\) \| (\d+)/(\d+)", up)
        facts = re.search(r"dropped for new facts \| (\d+)", up)
        if shown and facts:
            notes.append(f"{label} upgrade: {shown.group(1)}/{shown.group(2)} rewrites shown, {facts.group(1)} dropped for new facts")

    if read(f"{key}.coach_goal.tsv") or read(f"{key}.rep_goal.tsv"):
        cg, rg = coach(read(f"{key}.coach_goal.tsv")), repetition(calls_only(read(f"{key}.rep_goal.tsv"), "ABC"))
        print(f"| {label} + job interview goal | - | - | - | - | - | - | "
              f"{cell(cg, lambda x: f'{x[0]} / {x[2]}')} | {cell(cg, lambda x: f'{x[1]} / {x[2]}')} | "
              f"{cell(rg, lambda x: f'{x[0]} / {x[3]} turns')} | {cell(rg, lambda x: str(x[1]))} | {cell(rg, lambda x: str(x[2]))} | - |")
        share = lambda x: "-" if not x else f"{x[0]}/{x[1]} = {100 * x[0] / x[1]:.0f}%"
        notes.append(f"{label} goal: knows it (probes G) {share(goal_share(read(f'{key}.rep_probe.tsv'), 'G', True))} with no goal, "
                     f"{share(goal_share(read(f'{key}.rep_goal.tsv'), 'G', True))} with it; unprompted interview talk (A, B, C) "
                     f"{share(goal_share(read(f'{key}.rep.tsv'), 'ABC', False))} with no goal, "
                     f"{share(goal_share(read(f'{key}.rep_goal.tsv'), 'ABC', False))} with it")

logic = read("logic.txt")
if logic:
    print("\nLogic checks: " + ", ".join(l.strip() for l in logic.splitlines() if l.strip()))
for n in notes:
    print("Note: " + n)

if against:
    rows = []
    for key, label in BRAINS:
        base = baseline(os.path.join(against, f"{key}.txt"))
        if not base or not current.get(key):
            continue
        head, nums = base
        mine = []
        for name, old in nums.items():
            if name in current[key]:
                text, verdict = delta(name, old, current[key][name])
                mine.append(f"| {label} | {name} | {shown(old)} | {shown(current[key][name])} | {text} {verdict} |")
        if mine:
            rows.append(f"| {label} | baseline run | {head.get('date', '?')} {head.get('mode', '')} at {head.get('commit', '?')} | | |")
            rows += mine
    print(f"\nAgainst the baseline ({against}):")
    if rows:
        print("| brain | number | baseline | now | change |\n|---|---|---|---|---|")
        print("\n".join(rows))
    else:
        print("no brain here has a baseline number to compare")

# Verdicts (checks_can_fail.md): every step counts, and only a readable PASS passes.
results = []
for f in (l.split() for l in (logic or "").splitlines()):
    if len(f) >= 2:
        # The checks with canaries print "canary ok" first (checks_can_fail.md 5.6); without them the run is incomplete.
        canary = f[0] not in ("check_lessons", "check_turn_gate") or "canary ok" in (read(f"logic.{f[0]}.log") or "")
        results.append((f"logic {f[0]}", f[1] if f[1] != "PASS" or canary else "FAIL"))
if not results:
    results.append(("logic checks", "FAIL"))  # logic.txt missing or empty: the run is incomplete
for (key, label), st in steps.items():
    text = read(f"{key}.{label}")
    if st == "PASS" and label != "all":
        if label == "corr_spoken.txt":
            readable = spoken(text)
        elif label == "corr_upgrade.txt":
            readable = text and "rewrites shown" in text
        elif label.startswith("corr_"):
            readable = corrections(text)
        elif label.endswith(".tsv"):
            bad, good = broken(text)
            readable = good and not bad
        else:
            readable = first_token(text)
        if label.startswith("corr_") and "canary ok" not in (text or ""):
            readable = False  # its known-wrong lines weren't checked
        st = "PASS" if readable else "FAIL"
    results.append((f"{key} {label}", st))
count = {k: sum(st == k for _, st in results) for k in ("PASS", "FAIL", "SKIP", "TIMEOUT")}
for name, st in results:
    if st != "PASS":
        print(f"{st}: {name}")
print(f"\nRESULT: {count['PASS']} pass, {count['FAIL']} fail, {count['SKIP']} skip, {count['TIMEOUT']} timeout")
sys.exit(1 if count["FAIL"] + count["TIMEOUT"] else 3 if count["SKIP"] and not allow_skip else 0)
