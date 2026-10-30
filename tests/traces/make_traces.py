#!/usr/bin/env python3
"""Writes the hand-made turn traces in this folder (known_good_references_for_agents.md R2): made-up calls in the
trace format of EnglishPartner/TurnTrace.swift, so scripts/check_traces.sh runs with no phone and no real call.
Timings follow the 256 ms chunks and levels of the cases in missed_first_words.md, missed_first_words_2.md and the
resumed-answer rule (CLAUDE.md); the words are numbers like a real trace's. What should happen in each is in
expected.json, written by hand next to them.

    python3 tests/traces/make_traces.py

Each chunk carries what the app would hand the gate whatever the gate decides: the recogniser's words (the replay
hides them while idle, as CallEngine does), her recent words, and Smart Turn's answer on the quiet chunks of a turn.
No recorded actions: a hand-made trace has none.
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
CHUNK = 0.256
# TurnTrace.vocabulary (append only; check_traces refuses a trace whose hash differs).
VOCAB = [
    "a", "about", "accha", "acha", "achcha", "achha", "ah", "ahh", "am", "an", "and", "are", "at", "because", "believe",
    "but", "can", "do", "eh", "er", "erm", "err", "excuse", "for", "from", "guess", "haa", "haan", "han", "he", "his",
    "hm", "hmm", "hmmm", "hold", "hope", "how", "i", "i'm", "if", "in", "into", "is", "it", "it's", "kind", "know",
    "like", "matlab", "me", "mean", "mhm", "mm", "mmm", "my", "no", "of", "oh", "ok", "okay", "on", "one", "or", "our",
    "pardon", "please", "repeat", "right", "said", "sec", "second", "see", "she", "so", "sorry", "sort", "stop",
    "than", "that", "the", "their", "there", "they", "think", "this", "to", "uh", "uhh", "uhm", "um", "umm", "ummm",
    "very", "wait", "want", "was", "we", "were", "what", "who", "with", "yaani", "yeah", "yes", "you", "your",
]


def vocab_hash():
    h = 2166136261
    for byte in "\n".join(VOCAB).encode():
        h = ((h ^ byte) * 16777619) & 0xFFFFFFFF
    return h


class Trace:
    def __init__(self, level, step=1):
        self.level, self.step, self.t, self.lines, self.ids = level, step, 0.0, [], {}

    def code(self, word):
        if word in VOCAB:
            return -1 - VOCAB.index(word)
        return self.ids.setdefault(word, len(self.ids) + 1)

    def chunk(self, p, db, m=0, k=0, words=(), end=0, her=(), st=None):
        line = {"t": round(self.t, 3), "p": p, "db": db, "m": m, "k": k, "w": [self.code(w) for w in words], "e": end,
                "mw": sorted({self.code(w) for w in her}), "h": -1, "lv": self.level, "ps": self.step}
        if st is not None:
            line["st"] = st
        self.lines.append(line)
        self.t += CHUNK

    def quiet(self, secs, db=-68.0, p=0.03, **kw):
        for _ in range(round(secs / CHUNK)):
            self.chunk(p, db, **kw)

    def maya(self, line, secs, echo_db=-58.0, echo_p=0.4):
        """Her line playing: the mic hears her echo, under the learner's level."""
        for _ in range(round(secs / CHUNK)):
            self.chunk(echo_p, echo_db, m=1, her=line.split())

    def speak(self, text, probs, dbs, lag=2, before=(), **kw):
        """The learner speaking one chunk per prob/db; the recogniser's words trail by `lag` chunks."""
        words = text.split()
        n = len(probs)
        for i, (p, db) in enumerate(zip(probs, dbs)):
            shown = words[:max(0, min(len(words), round((i + 1 - lag) * len(words) / max(1, n - lag))))]
            self.chunk(p, db, words=list(before) + shown, **kw)
        return list(before) + words

    def pause(self, secs, words, st, end=0, **kw):
        """Quiet after speech: the words complete, Smart Turn's answer on every quiet chunk."""
        for _ in range(round(secs / CHUNK)):
            self.chunk(0.05, -66.0, words=words, end=end, st=st, **kw)

    def write(self, name):
        with open(os.path.join(HERE, name), "w") as f:
            f.write(json.dumps({"trace": 1, "vocab": vocab_hash(), "level": self.level, "hold": 0}) + "\n")
            for line in self.lines:
                f.write(json.dumps(line) + "\n")


def missed_first_words():
    """missed_first_words.md: her question ends, and the learner answers inside her ~1 s echo window with her own
    words ("Yes, I like cricket."), so no word is fresh. The answer carries on after the window: one turn, never
    dropped as her echo (before TurnGate's afterChunks it was dropped with no log line)."""
    tr = Trace(level=-38.0)
    tr.quiet(1.0)
    her = "i like cricket do you like cricket"
    tr.maya(her, 2.3)
    # Her audio has stopped; mayaTalking stays on for the echo window (under a second).
    said = tr.speak("yes i like", [0.92, 0.95, 0.97], [-39.0, -37.5, -38.0], lag=1, m=1, her=her.split())
    said = tr.speak("cricket", [0.96, 0.94, 0.9], [-37.0, -38.5, -40.0], lag=0, before=said, her=her.split())
    tr.pause(2.0, said, st=1, her=her.split())
    tr.quiet(1.5)
    tr.write("missed-first-words.jsonl")


def answer_split():
    """The resumed-answer rule: "I'm Hersh." then, 0.6-0.85 s after the turn ended and before a word of her reply,
    "A software engineer." One answer, not two turns."""
    tr = Trace(level=-38.0)
    tr.quiet(1.0)
    tr.maya("tell me about yourself", 2.0)
    tr.quiet(1.0, m=1)  # her echo window
    tr.quiet(0.5)
    said = tr.speak("i'm hersh", [0.93, 0.96, 0.95, 0.9], [-38.0, -37.2, -38.4, -39.5], lag=1)
    tr.pause(1.024, said, st=1)  # step 1: a finished sentence ends the turn after 1.0 s
    tr.quiet(0.512, k=1)  # her reply is being prepared, nothing audible yet; the learner goes on 0.77 s after the end
    said2 = tr.speak("a software engineer", [0.94, 0.97, 0.96, 0.95, 0.91], [-37.8, -37.0, -38.2, -38.8, -39.9], lag=1, k=1)
    tr.pause(2.6, said2, st=1)
    tr.quiet(1.0)
    tr.write("answer-split.jsonl")


def soft_voice():
    """A soft-voiced learner (level -48 dB, tuned) with a TV on 16-18 dB under them: the TV never starts a turn, the
    learner's quiet answer (-50 to -56 dB, some syllables at prob 0.6) is one turn and kept."""
    tr = Trace(level=-48.0)
    tr.quiet(0.8, db=-70.0)
    tr.maya("what do you do", 1.6, echo_db=-66.0)
    tr.quiet(1.0, m=1, db=-70.0)
    for p, db in ((0.85, -65.0), (0.9, -64.0), (0.88, -66.0), (0.7, -65.5), (0.92, -64.5), (0.6, -67.0)):
        tr.chunk(p, db)  # the TV: speech, too quiet to be the learner
    tr.quiet(0.8, db=-70.0)
    said = tr.speak("i work in a bank and i like my job", [0.62, 0.88, 0.93, 0.9, 0.6, 0.86, 0.91, 0.89, 0.8, 0.9],
                    [-55.0, -50.5, -51.0, -52.2, -56.0, -50.8, -51.5, -53.0, -54.0, -52.5], lag=2)
    tr.pause(2.0, said, st=1)
    tr.quiet(1.0, db=-70.0)
    tr.write("soft-voice.jsonl")


if __name__ == "__main__":
    missed_first_words()
    answer_split()
    soft_voice()
