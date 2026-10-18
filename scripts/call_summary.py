#!/usr/bin/env python3
"""Summarise a captured call, or put two side by side (known_good_references_for_agents.md R1).

    python3 scripts/call_summary.py <call dir>              # one call
    python3 scripts/call_summary.py <good dir> <bad dir>    # side by side, with the difference

A call dir is what scripts/capture_call.sh writes to ~/saybol_eval/calls/<date>-<label>/: console.log (the
app's stdout, each line prefixed "+<seconds since the capture started> "), practice_log.json, progress.json,
build.txt and notes.txt. Prints numbers only (counts, timings, route counts), never the words that were said;
read console.log itself for the lines. The patterns are the app's own print lines (CallEngine and friends);
scripts/check_call_summary.py fails if one of them is no longer in the Swift sources.
"""
import datetime
import json
import os
import re
import sys

# (key, label, regex on the line after its timestamp, the text as it appears in the Swift source)
COUNTS = [
    ("calls", "calls started", r"^timing: call start:", '"timing: call start:'),
    ("turns", "learner turns", r"^learner: ", 'print("learner: '),
    ("maya", "her lines", r"^maya: ", 'print("maya: '),
    ("turn_started", "turns started", r"^listen: turn started", '"listen: turn started"'),
    ("early", "recogniser early starts", r"^listen: recogniser started early", 'print("listen: recogniser started early")'),
    ("pause", "pause: waiting", r"^pause: waiting ", 'print("pause: waiting'),
    ("pause_empty", "pause: waiting with no text", r'^pause: waiting \(""\)', 'print("pause: waiting (\\"'),
    ("bargein_stop", "barge-in: stop", r"^barge-in: stop ", 'print("barge-in: stop'),
    ("cut_off", "she was cut off", r"^barge-in: she was cut off", 'print("barge-in: she was cut off'),
    ("echo_retry", "echo retries", r"^brain: reply began like an earlier one", '"brain: reply began like an earlier one, asking again"'),
    ("route_change", "audio route changes", r"^audio: route change", 'print("audio: route change'),
    ("rebuilt", "audio rebuilds", r"^audio: rebuilt", 'print("audio: rebuilt'),
    ("interrupted", "audio interruptions", r"^audio: interrupted$", 'print("audio: interrupted")'),
    ("muted", "speech while muted", r"^audio: speech while muted", 'print("audio: speech while muted")'),
]
# Lines where something the learner may have said went nowhere.
DROPS = [
    ("unheard", "listen: unheard", r"^listen: unheard ", 'print("listen: unheard '),
    ("early_dropped", "early start dropped", r"^listen: early start dropped", 'print("listen: early start dropped (no turn)")'),
    ("ignored_echo", "ignored: her own words", r"^ignored a turn \(her own words", 'print("ignored a turn (her own words'),
    ("ignored_fillers", "ignored: fillers", r"^ignored a turn \(only fillers", 'print("ignored a turn (only fillers'),
    ("ignored_no_words", "ignored: no words", r"^ignored a turn \(no words", 'print("ignored a turn (no words from the recogniser)")'),
    ("bargein_ignored", "barge-in: ignored", r"^barge-in: ignored ", 'print("barge-in: ignored'),
]
ERRORS = [
    ("reply failed", r"^reply failed", 'print("reply failed'),
    ("recap failed", r"^recap failed", 'print("recap failed'),
    ("voice failed", r"^voice failed on piece", 'print("voice failed on piece'),
    ("hints failed", r"^hints: generation failed", 'print("hints: generation failed'),
    ("audio gave up", r"^audio: gave up", 'print("audio: gave up'),
    ("Smarter couldn't load", r"^brain: Smarter couldn't load", 'print("brain: Smarter couldn\'t load'),
    ("not saved", r"^(progress|practice log) not saved", 'not saved: \\(error)")'),
]
# (key, label, regex whose first group is seconds, Swift source text)
TIMINGS = [
    ("tap_first_word", "tap to first word", r"^timing: tap to first word ([\d.]+) s", '"timing: tap to first word %.2f s (warm: %@)"'),
    ("first_word", "first word after learner stopped", r"^timing: first word ([\d.]+) s after the learner stopped",
     '"timing: first word %.2f s after the learner stopped'),
    ("pacing_wait", "turn end decided after", r"^timing: learner stopped, turn end decided after ([\d.]+) s",
     '"timing: learner stopped, turn end decided after %.2f s (pacing wait)"'),
    ("first_token", "brain first token", r"^timing: brain first token ([\d.]+) s", '"timing: brain first token %.2f s'),
    ("warm_up", "warm-up", r"^timing: warm-up ([\d.]+) s", '"timing: warm-up %.2f s, free memory'),
    ("kokoro", "Kokoro load", r"^timing: Kokoro load ([\d.]+) s", '"timing: Kokoro load %.2f s'),
    ("smarter_load", "Smarter load", r"^timing: Smarter load ([\d.]+) s", '"timing: Smarter load %.2f s, free memory'),
    ("recap", "recap ready", r"^timing: recap ready ([\d.]+) s", '"timing: recap ready %.1f s'),
]
# Free memory (MB) before and after a Smarter load, from the same line (small_model_code_does_the_work.md 1).
SMARTER_FREE = re.compile(r"^timing: Smarter load [\d.]+ s, free memory (\d+) -> (\d+) MB")
STAMP = re.compile(r"^\+(\d+(?:\.\d+)?) (.*)$")
PRACTICE_KEYS = ["seconds", "spoken", "turns", "replies", "firstWord", "replyAfter", "bargeIns", "droppedTurns",
                 "echoRetries", "hintsGenerated", "hintsOpened"]


def lines(path):
    """(seconds or None, text) per console line; a "# " line is the capture's own header."""
    out = []
    if not os.path.exists(path):
        return out
    for raw in open(path, errors="replace").read().splitlines():
        m = STAMP.match(raw)
        t, text = (float(m.group(1)), m.group(2)) if m else (None, raw)
        if not text.startswith("# "):
            out.append((t, text.strip()))
    return out


def pct(xs, p):
    """The p-th percentile, nearest rank, as the app's own median/p90 lines."""
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(len(xs) * p))] if xs else None


def started_at(path):
    """The capture's start time from build.txt's "captured:" line, if any."""
    try:
        for line in open(path):
            if line.startswith("captured:"):
                return datetime.datetime.fromisoformat(line.split(":", 1)[1].strip())
    except (OSError, ValueError):
        pass
    return None


def practice(path, since):
    """The practice_log records of this capture: calls that started at or after `since` (the last call if unknown)."""
    try:
        calls = json.load(open(path)).get("calls", [])
    except (OSError, ValueError, AttributeError):
        return None
    if not calls:
        return []
    if since is None:
        return calls[-1:]
    def when(c):
        try:
            d = datetime.datetime.fromisoformat(c["date"].replace("Z", "+00:00"))
            return d if d.tzinfo else d.replace(tzinfo=since.tzinfo)
        except (KeyError, ValueError, AttributeError):
            return None
    floor = since if since.tzinfo else since.astimezone()
    return [c for c in calls if (w := when(c)) is not None and w >= floor - datetime.timedelta(seconds=5)]


def summarise(folder):
    """A flat dict of numbers (and a few strings) for one call dir."""
    log = lines(os.path.join(folder, "console.log"))
    s = {"label": os.path.basename(os.path.normpath(folder)), "lines": len(log)}
    for key, _, rx, _ in COUNTS + DROPS:
        s[key] = sum(1 for _, text in log if re.search(rx, text))
    s["drops"] = sum(s[key] for key, *_ in DROPS)
    s["errors"] = sum(1 for _, text in log for _, rx, _ in ERRORS if re.search(rx, text))
    for key, _, rx, _ in TIMINGS:
        s[key] = [float(m.group(1)) for _, text in log if (m := re.search(rx, text))]
    s["smarter_free"] = [(int(m.group(1)), int(m.group(2))) for _, text in log if (m := SMARTER_FREE.search(text))]
    stamps = [t for t, _ in log if t is not None]
    s["span"] = round(stamps[-1] - stamps[0], 1) if len(stamps) > 1 else None
    # Learner line to her next line, from the capture's own timestamps (0 when the console had none).
    gaps, pending = [], None
    for t, text in log:
        if t is None:
            continue
        if text.startswith("learner: "):
            pending = t
        elif text.startswith("maya: ") and pending is not None:
            gaps.append(round(t - pending, 2))
            pending = None
    s["learner_to_maya"] = gaps
    s["build"] = "?"
    try:
        for line in open(os.path.join(folder, "build.txt")):
            if line.startswith("commit:"):
                s["build"] = line.split(":", 1)[1].strip()
    except OSError:
        pass
    records = practice(os.path.join(folder, "practice_log.json"), started_at(os.path.join(folder, "build.txt")))
    s["practice_calls"] = None if records is None else len(records)
    routes = {}
    for c in records or []:
        for k, v in (c.get("routes") or {}).items():
            if isinstance(v, int):
                routes[k] = routes.get(k, 0) + v
    s["routes"] = routes
    for k in PRACTICE_KEYS:
        vals = [c[k] for c in records or [] if isinstance(c.get(k), (int, float))]
        s["log_" + k] = round(sum(vals), 2) if k not in ("firstWord", "replyAfter") else (pct(vals, 0.5) if vals else None)
    return s


def rows(s):
    """(label, value) rows for printing; timing lists become "p50 / p90 (n)"."""
    def timing(xs):
        return f"{pct(xs, 0.5):.2f} / {pct(xs, 0.9):.2f} s ({len(xs)})" if xs else "-"
    out = [("build", s["build"]), ("console lines", s["lines"]),
           ("capture span", f"{s['span']} s" if s["span"] is not None else "-")]
    out += [(label, s[key]) for key, label, *_ in COUNTS]
    out += [("drops (all below)", s["drops"])] + [("  " + label, s[key]) for key, label, *_ in DROPS]
    out += [("errors", s["errors"])]
    out += [(label + " p50 / p90", timing(s[key])) for key, label, *_ in TIMINGS]
    out += [("learner line to her line p50 / p90", timing(s["learner_to_maya"]))]
    low = min(s["smarter_free"], key=lambda ba: ba[1], default=None)
    out += [("free memory around Smarter load (lowest)", f"{low[0]} -> {low[1]} MB" if low else "-")]
    pc = s["practice_calls"]
    out += [("practice_log calls", "missing" if pc is None else pc)]
    out += [("  log " + k, "-" if s["log_" + k] is None else s["log_" + k]) for k in PRACTICE_KEYS]
    for k in sorted(s["routes"]):
        out.append((f"  route {k}", s["routes"][k]))
    return out


def number(v):
    m = re.match(r"^(-?[\d.]+)", str(v))
    return float(m.group(1)) if m else None


def main(argv):
    dirs = argv[1:]
    if len(dirs) not in (1, 2) or any(not os.path.isdir(d) for d in dirs):
        print(__doc__.strip().split("\n\n")[1])
        print("call_summary: give one or two call folders" + "".join(f"; not a folder: {d}" for d in dirs if not os.path.isdir(d)))
        return 2
    sums = [summarise(d) for d in dirs]
    if len(sums) == 1:
        print(f"call {sums[0]['label']}")
        for label, value in rows(sums[0]):
            print(f"  {label:<44} {value}")
        return 0
    a, b = (dict(rows(s)) for s in sums)
    labels = [label for label, _ in rows(sums[0])] + [label for label, _ in rows(sums[1]) if label not in a]
    print(f"  {'':<44} {sums[0]['label'][:24]:<26} {sums[1]['label'][:24]:<26} difference")
    for label in labels:
        x, y = a.get(label, "-"), b.get(label, "-")
        nx, ny = number(x), number(y)
        diff = f"{ny - nx:+g}" if nx is not None and ny is not None and nx != ny and label != "build" else ""
        print(f"  {label:<44} {str(x):<26} {str(y):<26} {diff}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
