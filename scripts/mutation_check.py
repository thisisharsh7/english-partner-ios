#!/usr/bin/env python3
"""Can the checks fail? (checks_can_fail.md) Each mutation below breaks one piece of the app (or of the eval)
in a temp copy of the repo; its check must then FAIL. A check that still passes is blind to that break.

    python3 scripts/mutation_check.py [--quick] [--only name,name] [--list]

--quick runs 9 (rules, garbled x2, sift, keepsFacts, Safety, TurnGate x2, call_summary), as eval_all's logic step; the full
run takes ~10 min (one swiftc build per mutation). Per mutation: KILLED (the check failed or timed out),
SURVIVED (it passed: blind), INVALID (the mutated code didn't compile), STALE (its `old` text isn't in the file
exactly once, so a refactor can't retire it silently). Exit 0 when every mutation is killed, 1 on a survivor
or an invalid one not in KNOWN_BLIND, 2 on a stale mutation or a check that fails before any mutation.
The real tree is never touched: the copy is in $TMPDIR and deleted at the end.
"""
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIMIT = 120  # seconds per check run

APP = "EnglishPartner/Hints.swift EnglishPartner/Safety.swift EnglishPartner/Brain.swift EnglishPartner/Persona.swift " \
      "EnglishPartner/Lesson.swift EnglishPartner/Variety.swift"
CHECKS = {
    "check_lessons": ["sh", "scripts/check_lessons.sh"],
    "check_turn_gate": ["sh", "scripts/check_turn_gate.sh"],
    "check_speed": ["sh", "scripts/check_speed.sh"],
    "check_variety": ["sh", "scripts/check_variety.sh"],
    "hints_check": ["sh", "-c", f'xcrun swiftc -swift-version 5 -enable-bare-slash-regex -parse-as-library -o "$TMPDIR/hints_check" '
                                f'tests/hints_check/main.swift {APP} && "$TMPDIR/hints_check"'],
    "check_judge": ["sh", "scripts/check_judge.sh"],
    "check_corrections_stub": ["sh", "scripts/check_corrections_stub.sh"],
    "check_summary": ["python3", "tests/eval/check_summary.py"],
    "check_pins": ["python3", "scripts/check_pins.py"],
    "check_call_summary": ["python3", "scripts/check_call_summary.py"],
    "check_screens": ["python3", "scripts/check_screens.py"],
    "check_mine_rules": ["python3", "scripts/check_mine_rules.py"],
    "check_traces": ["sh", "scripts/check_traces.sh"],
    "check_make_bank": ["python3", "scripts/check_make_bank.py"],
    "check_good_tags": ["python3", "scripts/check_good_tags.py"],
}

L, J, T = "EnglishPartner/Lesson.swift", "EnglishPartner/LessonJudge.swift", "EnglishPartner/TurnGate.swift"
A = "EnglishPartner/RecapAhead.swift"


def early(signature, value):
    """Make a function return `value` before its body runs."""
    return signature, f"{signature} if true {{ return {value} }}"


# (name, file, old, new, check, quick). The first 28 are the note's iOS table, in its order.
MUTATIONS = [
    ("ruleFix never fixes", L, *early("static func ruleFix(_ line: String, global: Bool = false) -> String? {", "nil"), "check_lessons", True),
    ("ruleFix always is -> are", L, "static func ruleFix(_ line: String, global: Bool = false) -> String? {",
     'static func ruleFix(_ line: String, global: Bool = false) -> String? { if line.contains(" is ") '
     '{ return line.replacingOccurrences(of: " is ", with: " are ") }', "check_lessons", False),
    ("globalRules fire in every lesson", L, "for (regex, template) in rules + (global ? globalRules : []) {",
     "for (regex, template) in rules + globalRules {", "check_lessons", False),
    ("garbled accepts everything", L, *early("static func garbled(_ clause: String, isWord: (String) -> Bool, strict: Bool = false) -> Bool {", "false"), "check_lessons", True),
    ("garbled rejects everything", L, *early("static func garbled(_ clause: String, isWord: (String) -> Bool, strict: Bool = false) -> Bool {", "true"), "check_lessons", True),
    ("fragmented never true", L, *early("static func fragmented(_ text: String) -> Bool {", "false"), "check_lessons", False),
    ("sift passes pairs through", L, *early("static func sift(_ pairs: [SayBetter], isWord: (String) -> Bool = { _ in true }, strict: Bool = false) -> (pairs: [SayBetter], skipped: Int) {",
                                            "(pairs, 0)"), "check_lessons", True),
    ("sift returns no pairs", L, *early("static func sift(_ pairs: [SayBetter], isWord: (String) -> Bool = { _ in true }, strict: Bool = false) -> (pairs: [SayBetter], skipped: Int) {",
                                        "([], 0)"), "check_lessons", False),
    ("isFix always true", L, *early("static func isFix(said: String, better: String) -> Bool {", "true"), "check_lessons", False),
    ("keepsMeaning always true", L, *early("static func keepsMeaning(from line: String, to fixed: String) -> Bool {", "true"), "check_lessons", False),
    ("keepsFacts always passes", L, *early("static func keepsFacts(_ rewrite: String, from lines: [String]) -> Bool {", "true"), "check_lessons", True),
    ("changes returns no spans", L, *early("static func changes(said: String, better: String) -> (removed: [Range<String.Index>], added: [Range<String.Index>]) {",
                                           "([], [])"), "check_lessons", False),
    ("articleOnly always false", L, *early("static func articleOnly(said: String, better: String) -> Bool {", "false"), "check_lessons", False),
    ("clearLine always nil", L, *early("static func clearLine(_ lines: [String], isWord: (String) -> Bool = { _ in true }) -> String? {", "nil"),
     "check_lessons", False),
    ("Safety.check always nil", "EnglishPartner/Safety.swift", *early("static func check(_ learner: String) -> Kind? {", "nil"), "check_lessons", True),
    ("Safety idiom exclusion empty", "EnglishPartner/Safety.swift",
     'static func withoutIdioms(_ t: String) -> String { idioms.reduce(t) { $0.replacing($1, with: " ") } }',
     "static func withoutIdioms(_ t: String) -> String { t }", "check_lessons", False),
    ("ReplyCap a no-op", "EnglishPartner/LevelGate.swift", *early("/// What to say now for this piece of the reply.\n    mutating func pass(_ piece: String) -> [String] {", "[piece]"), "check_lessons", False),
    ("Persona.withoutIntro identity", "EnglishPartner/Persona.swift",
     *early("static func withoutIntro(_ piece: String, name: String, learner: String) -> String {", "piece"), "check_lessons", False),
    ("TurnGate accepts every candidate", T, "        case .candidate:\n            count(",
     "        case .candidate:\n            if true { mode = .turn; return .bargeIn }\n            count(", "check_turn_gate", True),
    ("TurnGate rejects every candidate", T, "        case .candidate:\n            count(",
     "        case .candidate:\n            if true { reset(); return .dropCandidate }\n            count(", "check_turn_gate", True),
    ("TurnGate.isEcho always false", T, *early("static func isEcho(_ words: [String], mayaWords: Set<String>) -> Bool {", "false"), "check_turn_gate", False),
    ("notUnderstood always false", "EnglishPartner/SpeakingSpeed.swift",
     *early('static func notUnderstood(_ text: String, name: String = "") -> Bool {', "false"), "check_speed", False),
    ("repeatAsk always false", "EnglishPartner/SpeakingSpeed.swift",
     'static func repeatAsk(_ text: String, name: String = "") -> Bool { ask(text, name: name) == .again }',
     'static func repeatAsk(_ text: String, name: String = "") -> Bool { false }', "check_speed", False),
    ("repeat goes to the brain", "EnglishPartner/SpeakingSpeed.swift",
     "case .again?: return canReplay && !afterReplay ? .replay : .simpler", "case .again?: return .simpler", "check_speed", False),
    ("speed request always nil", "EnglishPartner/SpeakingSpeed.swift",
     *early('static func request(_ text: String, name: String = "") -> Request? {', "nil"), "check_speed", False),
    ("Variety.sameQuestion always false", "EnglishPartner/Variety.swift",
     *early("static func sameQuestion(_ a: String, _ b: String) -> Bool {", "false"), "check_variety", False),
    ("Hints.starter returns the sentence", "EnglishPartner/Hints.swift",
     *early("static func starter(from sentence: String) -> String {", "sentence"), "hints_check", False),
    ("LessonJudge.isWord always true", J, "static func isWord(_ word: String) -> Bool { embedding?.contains(word) ?? true }",
     "static func isWord(_ word: String) -> Bool { true }", "check_judge", False),
    ("LessonJudge.review skips keepsMeaning", J,
     "if let i = ruled.firstIndex(of: pair.said), SayBetter.keepsMeaning(from: pair.said, to: pair.better) { fixed[i] = pair.better }",
     "if let i = ruled.firstIndex(of: pair.said) { fixed[i] = pair.better }", "check_judge", False),
    ("LessonJudge.review drops the code rules", J, "let ruled = lines.map { SayBetter.ruleFix($0, global: global) ?? $0 }",
     "let ruled = lines", "check_judge", False),
    # Added with the fixes (9 Oct): the facts leak, the eval's new gates, the stub step and summary.py.
    ("addsFacts never true", L, *early("static func addsFacts(said: String, better: String) -> Bool {", "false"), "check_lessons", False),
    ("keepsMeaning lets padded additions through", L,
     "if dropped.isEmpty { return added.isEmpty || (added.count < 3 && distance(a, b) > added.count) }",
     "if dropped.isEmpty { return added.isEmpty || distance(a, b) > added.count }", "check_lessons", False),
    ("model failures not counted", J, "if answer == nil { modelFailures += 1 }", "", "check_corrections_stub", False),
    ("spoken recall not gated", "tests/corrections/main.swift", "&& valid * 4 >= fixes ", "", "check_corrections_stub", False),
    ("upgrade counts a copied answer", "tests/corrections/main.swift",
     "if Lesson.normalized(text) == Lesson.normalized(it.text) { copied += 1; continue }", "", "check_corrections_stub", False),
    ("summary always exits 0", "tests/eval/summary.py",
     'sys.exit(1 if count["FAIL"] + count["TIMEOUT"] else 3 if count["SKIP"] and not allow_skip else 0)', "sys.exit(0)",
     "check_summary", False),
    ("summary scores <error> replies as clean", "tests/eval/summary.py", "readable = good and not bad", "readable = good",
     "check_summary", False),
    # Added with the instant call (delight_without_friction.md): her greeting in sentence pieces.
    ("Persona.pieces returns the whole line", "EnglishPartner/Persona.swift",
     *early("static func pieces(_ line: String) -> [String] {", "[line]"), "check_lessons", False),
    ("Intent.farewell always false", "EnglishPartner/Intent.swift",
     *early("static func farewell(_ text: String) -> Bool {", "false"), "check_lessons", False),
    # Added with download pinning (pocketty_learnings.md 1).
    ("Smart Turn downloads from main", "EnglishPartner/SmartTurn.swift",
     "resolve/75f069717f500947195fa1945c46ddb472559cff/", "resolve/main/", "check_pins", False),
    ("Kokoro pin dropped", "EnglishPartner/EnglishPartnerApp.swift",
     '"FluidInference/kokoro-82m-coreml": "d93c5f3eed11847fb81bd6d6a76665e133d7ca77",', "", "check_pins", False),
    ("FluidAudio patch step dropped", "scripts/fetch_vendor.sh",
     'revision == "main" ? mapRevision(repoPath, default: revision) : revision', "revision", "check_pins", False),
    # Added with the coach marks (hand_drawn_coach_marks.md).
    ("Coach.next ignores seen", "EnglishPartner/Coach.swift",
     "return s.seen.contains(.hint) || s.hintsEverOpened ? nil : .hint", "return s.hintsEverOpened ? nil : .hint",
     "check_lessons", False),
    ("Coach.next ignores outranking transient", "EnglishPartner/Coach.swift",
     "if s.outranked || s.shownThisCall || s.lastDay == s.today { return nil }",
     "if s.shownThisCall || s.lastDay == s.today { return nil }", "check_lessons", False),
    ("Coach.next ignores the day", "EnglishPartner/Coach.swift",
     "if s.outranked || s.shownThisCall || s.lastDay == s.today { return nil }",
     "if s.outranked || s.shownThisCall { return nil }", "check_lessons", False),
    # Added with the poorly heard recap (accents_narrowing_raw_text.md 8).
    ("poorlyHeard never true", L, *early("static func poorlyHeard(_ lines: [String], isWord: (String) -> Bool = { _ in true }) -> Bool {", "false"),
     "check_lessons", False),
    ("strict sift keeps three pairs", L, "return (Array(rank(out).prefix(strict ? 1 : 3)), skipped)",
     "return (Array(rank(out).prefix(3)), skipped)", "check_lessons", False),
    ("strict garble skips capitals", L, "guard let first = clause[token.range].first, strict || first.isLowercase,",
     "guard let first = clause[token.range].first, first.isLowercase,", "check_lessons", False),
    # Added with the call capture kit (known_good_references_for_agents.md R1).
    ("call_summary misreads the timestamps", "scripts/call_summary.py",
     r'STAMP = re.compile(r"^\+(\d+(?:\.\d+)?) (.*)$")', r'STAMP = re.compile(r"^\+(\d+) (.*)$")', "check_call_summary", True),
    ("call_summary counts no drops", "scripts/call_summary.py",
     's["drops"] = sum(s[key] for key, *_ in DROPS)', 's["drops"] = 0', "check_call_summary", False),
    ("capture_call copies no turn trace", "scripts/capture_call.sh", "for t in $traces; do", "for t in; do",
     "check_call_summary", False),
    # Added with the brain and phone memory pick (small_model_code_does_the_work.md 1).
    ("a Smarter load failure ends the call", "EnglishPartner/BrainPick.swift", "if !smarterFailed { return .smarter }",
     "if !smarterFailed { return .smarter } else { return nil }", "check_lessons", False),
    ("Smarter offered on every phone", "EnglishPartner/BrainPick.swift",
     *early("static func offersSmarter(physicalMemory: UInt64) -> Bool {", "true"), "check_lessons", False),
    # Added with the goal check backed by evidence (small_model_code_does_the_work.md 3.2).
    ("goal evidence not checked", L, "for claim in claims where ids.contains(claim.id) && verified(evidence: claim.evidence, line: line) {",
     "for claim in claims where ids.contains(claim.id) {", "check_lessons", False),
    ("goal evidence skips the filler floor", L, "guard said.filter({ !evidenceFillers.contains($0) }).count >= 2, words.count >= said.count",
     "guard !said.isEmpty, words.count >= said.count", "check_lessons", False),
    # Added with the opt-in interview feedback link (moats_when_code_is_cheap.md 6.5).
    ("interview feedback after every recap", "EnglishPartner/Recap.swift",
     "guard let lesson, lesson.completed, lesson.lesson.isInterview else { return nil }",
     "guard let lesson else { return nil }", "check_lessons", False),
    # Added with the recap's "not sure" path (small_model_code_does_the_work.md 3.1).
    ("recap conflict counts as agreement", L, "if let ruled { return keepsMeaning(from: ruled, to: model) ? .conflict : .rule }",
     "if let ruled { return keepsMeaning(from: ruled, to: model) ? .both : .rule }", "check_lessons", False),
    ("recap conflict shows as Better", J, "if sources[i] == .conflict { fixed[i] = nil; unsure += 1; unsureLines.append(lines[i]) }", "",
     "check_corrections_stub", False),
    ("recap second check ignored", J,
     "if sources[i] == .model, let verify, await !verify(lines[i], better) { fixed[i] = nil; unsure += 1; unsureLines.append(lines[i]) }", "",
     "check_judge", False),
    # Added with Apple's recap by guided generation (small_model_code_does_the_work.md 2.1).
    ("recap parse failures not counted", J, "if !answer.isEmpty && got.count < part.count {", "if false {",
     "check_corrections_stub", False),
    # Added with the saved eval baseline (known_good_references_for_agents.md R4).
    ("baseline deltas better and worse swapped", "tests/eval/summary.py",
     'return text, "better" if (change > 0) == (key in HIGHER_BETTER) else "worse"',
     'return text, "worse" if (change > 0) == (key in HIGHER_BETTER) else "better"', "check_summary", False),
    # Added with recorded brain answers and their replay (known_good_references_for_agents.md R4).
    ("replay passes a stale recording", "tests/corrections/main.swift",
     "if part.promptHash != prompts || part.rulesHash != rules {", "if false {", "check_corrections_stub", False),
    ("replay passes a question it has no answer for", "tests/corrections/main.swift", "if tape.misses > 0 {", "if false {",
     "check_corrections_stub", False),
    ("recap rank keeps the model's order", L, *early("static func rank(_ pairs: [SayBetter]) -> [SayBetter] {", "pairs"),
     "check_corrections_stub", False),
    # Added with irregular verbs' regular pasts in keepsMeaning (buyed -> bought; known_good_references_for_agents.md R4).
    ("keepsMeaning rejects buyed -> bought", L, *early("static func wrongPast(_ word: String) -> [String]? {", "nil"),
     "check_lessons", False),
    # Added with since -> for in keepsMeaning (the shape mine_rules found, 29 Oct).
    ("keepsMeaning rejects since -> for", L,
     " || grammarBack.contains { g in otherForms.contains { $0.contains(word) && $0.contains(g) } }", "", "check_lessons", False),
    # Added with the recogniser's confidence in the poorly heard recap (accents_narrowing_raw_text.md 8).
    ("poorlyHeard ignores recogniser confidence", L, *early("static func poorlyHeard(confidence: [Double]) -> Bool {", "false"),
     "check_lessons", False),
    # Added with offline rule mining (ai_once_replay_as_code.md R3).
    ("mine_rules mines one source's edits", "scripts/mine_rules.py", "if len(by_source) < 2:", "if len(by_source) < 1:",
     "check_mine_rules", False),
    # Added with turn trace replay (known_good_references_for_agents.md R2).
    ("TurnPacing.resumes never true", "EnglishPartner/TurnPacing.swift", "secs <= resumeSecs && !heard.contains(where: \\.isLetter)",
     "false && secs <= resumeSecs", "check_traces", False),
    ("an answer in her echo window waits for fresh words", T, "if !c.mayaTalking && learner { afterChunks += 1 }",
     "if false && learner { afterChunks += 1 }", "check_traces", False),
    # Added with the fixture screenshots (known_good_references_for_agents.md R3).
    ("screens.sh carries on with a locked phone", "scripts/screens.sh", 'if [ "$state" = locked ]; then', "if false; then",
     "check_screens", False),
    # Added with the B1/B2 reply cap (small_model_code_does_the_work.md 2.3).
    ("LongCap a no-op", "EnglishPartner/LevelGate.swift",
     *early("/// What to say now for this piece, within three sentences and 40 words.\n    mutating func pass(_ piece: String) -> [String] {", "[piece]"),
     "check_lessons", False),
    ("LongCap ignores the word budget", "EnglishPartner/LevelGate.swift", "if kept >= Self.maxSentences || words + n > Self.maxWords {",
     "if kept >= Self.maxSentences {", "check_lessons", False),
    # Added with the mid-call correction gate (small_model_code_does_the_work.md 2.3).
    ("Persona.corrects never true", "EnglishPartner/Persona.swift",
     *early("static func corrects(_ sentence: String, learner: String) -> Bool {", "false"), "check_lessons", False),
    ("corrects ignores the learner's words", "EnglishPartner/Persona.swift",
     " || contentWords(sentence).intersection(contentWords(learner)).count >= 2", "", "check_lessons", False),
    ("SentenceGate says a later breaking sentence", "EnglishPartner/LevelGate.swift",
     "if breaks(current) { cut = true } else { out.append(current) }\n            current = \"\"",
     "out.append(current)\n            current = \"\"", "check_lessons", False),
    # Added with the made-up life gate (small_model_code_does_the_work.md 2.3).
    ("Persona.inventsLife never true", "EnglishPartner/Persona.swift",
     *early("static func inventsLife(_ sentence: String) -> Bool {", "false"), "check_lessons", False),
    ("inventsLife ignores a denial", "EnglishPartner/Persona.swift",
     "return !s.contains(#/ (ai|not|no|don't|doesn't|didn't|never|nowhere|wish|imagine|pretend|phone|app|cloud|internet|computer) /#)",
     "return true", "check_lessons", False),
    # Added with the lesson question banks (ai_once_replay_as_code.md R2).
    ("a schema 1 file keeps its banks", L, "guard catalog.schema < 2 else { return catalog }", "return catalog", "check_lessons", False),
    ("bankProblems passes any hint", L, "for h in q.hints where !(1...10).contains(words(h)) || !Self.firstPerson(h) {",
     "for h in q.hints where false {", "check_lessons", False),
    ("bankQuestion never matches", L, *early("func bankQuestion(for herLine: String) -> BankQuestion? {", "nil"), "check_lessons", False),
    ("bank hints ignored", "EnglishPartner/Hints.swift", "options: authored ?? canned, generated: false)", "options: canned, generated: false)",
     "hints_check", False),
    ("bank question still asks the model for hints", "EnglishPartner/Hints.swift",
     "        if authored != nil { return }  // the owner's hints: nothing to generate\n", "", "hints_check", False),
    ("make_bank skips the app's checks", "scripts/make_bank.py", '    found = problems(les["id"], drafts)',
     "    found = [[] for _ in drafts]", "check_make_bank", False),
    # Added with the recap grammar behind a flag (small_model_code_does_the_work.md 2.2).
    ("recap grammar never passed to the brain", J, "grammar: useGrammar ? recapGrammar(lines.count) : nil)", "grammar: nil)",
     "check_corrections_stub", False),
    ("fitsRecapGrammar allows a missing line", J, "return rows.count == count && rows.enumerated()",
     "return rows.count <= count && rows.enumerated()", "check_judge", False),
    # Added with the coach rule-break counts (small_model_code_does_the_work.md 2.3).
    ("summary counts no mid-call correction", "tests/eval/summary.py", "    if CORRECTS.search(s):\n        return True\n", "",
     "check_summary", False),
    # Added with the recap verdict cache (ai_once_replay_as_code.md R4).
    ("recap cache keeps stale keys", "EnglishPartner/RecapCache.swift", "        stamp = v.stamp\n        entries = []\n",
     "        stamp = v.stamp\n", "check_lessons", False),
    ("recap cache hits across brains", "EnglishPartner/RecapCache.swift",
     "hash([normalised(line), v.rules, v.brain, scene].joined(separator: \"\\n\"))",
     "hash([normalised(line), v.rules, scene].joined(separator: \"\\n\"))", "check_lessons", False),
    ("recap cache answers under an old stamp", "EnglishPartner/RecapCache.swift",
     "        guard stamp == v.stamp else { return nil }\n", "", "check_lessons", False),
    ("recap cache lines still asked", J, "let ask = lines.filter { known[$0] == nil && early[$0] == nil }",
     "let ask = lines.filter { early[$0] == nil }", "check_judge", False),
    ("a failed recap kept as clean", J, "if !failed {  // a failed", "if true {  // a failed", "check_judge", False),
    ("recap cache hits not logged", "EnglishPartner/PracticeLog.swift",
     "guard n > 0, let i = log.calls.lastIndex(where: { $0.date == date }) else { return }",
     "guard n < 0, let i = log.calls.lastIndex(where: { $0.date == date }) else { return }", "check_lessons", False),
    ("Forget keeps the recap cache", "EnglishPartner/Remembered.swift",
     'static let forgetFiles = ["progress.json", "practice_log.json", "recap_cache.json"]',
     'static let forgetFiles = ["progress.json", "practice_log.json"]', "check_lessons", False),
    # Added with the R2 leftovers (ai_once_replay_as_code.md R2).
    ("bank keywords never join the goals", L, "        guard let bank = questions, !bank.isEmpty else { return goals }\n        return goals.map",
     "        guard let bank = questions, bank.isEmpty else { return goals }\n        return goals.map", "check_lessons", False),
    ("askNext ignores what she asked", L, "filter { q in !asked.contains { ChatVariety.sameQuestion($0, q.question) } }",
     "filter { _ in true }", "check_lessons", False),
    # Added with the known-good tags (known_good_references_for_agents.md R5).
    ("bisect_traces blames a commit it can't judge", "scripts/bisect_traces.sh",
     '(it can\'t judge this commit), skipped"; exit 125 ;;', '(it can\'t judge this commit), skipped"; exit 1 ;;',
     "check_good_tags", False),
    ("tag_good pushes without --push", "scripts/tag_good.sh", 'if [ "$push" -eq 1 ]; then', "if true; then", "check_good_tags", False),
    ("tag_good moves an existing tag", "scripts/tag_good.sh", '  echo "tag_good: $tag already marks another commit',
     '  git tag -d "$tag" >/dev/null; git tag -a "$tag" -m moved "$commit"; exit 0\n  echo "tag_good: $tag already marks another commit',
     "check_good_tags", False),
    # Added with the recap during the call (speed_budget.md 2).
    ("a recap batch starts before six lines wait", A, "return lines.count >= Self.size ? Array(lines.prefix(Self.size)) : nil",
     "return lines.isEmpty ? nil : Array(lines.prefix(Self.size))", "check_lessons", False),
    ("a Qwen brain checks lines while she speaks", A, "return brain == .apple || learnerTalking", "return true", "check_lessons", False),
    ("a recap batch starts on a hot phone or over her reply", A,
     "guard flying.isEmpty, misses < Self.maxMisses, !hot, !thinking else { return false }",
     "guard flying.isEmpty, misses < Self.maxMisses else { return false }", "check_lessons", False),
    ("a failed recap batch is kept", A, "        guard !failed else { misses += 1; return }\n", "", "check_lessons", False),
    ("a cut recap batch counts as a miss", A, "        guard !cut else { return }\n", "", "check_lessons", False),
    ("a recap batch asks a line the cache knows", A, "!known.contains($0) && verdicts[$0] == nil", "verdicts[$0] == nil", "check_lessons", False),
    ("recap lines keep repeats", L, " && seen.insert($0.lowercased()).inserted }.suffix(12))", " }.suffix(12))", "check_lessons", False),
    ("lines checked in the call asked again at hang-up", J, "let ask = lines.filter { known[$0] == nil && early[$0] == nil }",
     "let ask = lines.filter { known[$0] == nil }", "check_judge", False),
    ("fixes from the call never reach the recap", J, "guard let fix = (known[line] ?? early[line]) ?? nil else { return nil }",
     "guard let fix = known[line] ?? nil else { return nil }", "check_judge", False),
    ("not sure lines from the call not counted", J, "let unsure = reviewed.unsure + ahead.filter(doubted.contains).count",
     "let unsure = reviewed.unsure", "check_judge", False),
    ("clean lines from the call not kept", J, "for line in ask + ahead where", "for line in ask where", "check_judge", False),
    # Added with the voice warm-up at several lengths (speed_budget.md 3).
    ("the voice warm-up skips a length", "EnglishPartner/Persona.swift",
     '        "Tell me a little more about what you did there.",\n', "", "check_lessons", False),
    # Added with Smarter's shorter first piece (speed_budget.md 4).
    ("Smarter's first piece waits for ten words", "EnglishPartner/Brain.swift", "if n > (first ? firstCap : 14)",
     "if n > (first ? Self.firstCap : 14)", "check_lessons", False),
    # Added with the recap's speaking pace (recap_feedback_quality.md P5).
    ("pace shown for little speech", "EnglishPartner/Recap.swift",
     "guard words >= minWords, seconds >= minSeconds else { return nil }", "guard seconds > 0 else { return nil }",
     "check_lessons", False),
    ("pace shows a rate nobody speaks at", "EnglishPartner/Recap.swift", "return plausible.contains(rate) ? rate : nil",
     "return rate", "check_lessons", False),
    ("pace counts her words too", "EnglishPartner/Recap.swift",
     "let words = transcript.filter(\\.fromLearner).reduce(0) { $0 + $1.text.split(separator: \" \").count }",
     "let words = transcript.reduce(0) { $0 + $1.text.split(separator: \" \").count }", "check_lessons", False),
    # Added with coach mark C (hand_drawn_coach_marks.md 4).
    ("mark C shows with nothing remembered", "EnglishPartner/Coach.swift",
     "return s.seen.contains(.remembers) || !s.remembered || s.callIndex < 1 ? nil : .remembers",
     "return s.seen.contains(.remembers) || s.callIndex < 1 ? nil : .remembers", "check_lessons", False),
    ("mark C shows again", "EnglishPartner/Coach.swift",
     "return s.seen.contains(.remembers) || !s.remembered || s.callIndex < 1 ? nil : .remembers",
     "return !s.remembered || s.callIndex < 1 ? nil : .remembers", "check_lessons", False),
    ("mark C shows before the first call", "EnglishPartner/Coach.swift",
     "return s.seen.contains(.remembers) || !s.remembered || s.callIndex < 1 ? nil : .remembers",
     "return s.seen.contains(.remembers) || !s.remembered ? nil : .remembers", "check_lessons", False),
    # Added with "Sorry, I missed that" (duolingo_video_call.md 3.1).
    ("missed asks twice in a row", "EnglishPartner/MissedTurn.swift", "return !lastMissed && asked < maxPerCall",
     "return asked < maxPerCall", "check_turn_gate", False),
    ("missed asks all call", "EnglishPartner/MissedTurn.swift", "return !lastMissed && asked < maxPerCall",
     "return !lastMissed", "check_turn_gate", False),
    ("missed asks for a quieter voice", "EnglishPartner/MissedTurn.swift",
     "guard t.held || (t.levelKnown && t.share >= TurnGate.loudShare) else { return false }", "", "check_turn_gate", False),
    ("missed asks after a cough", "EnglishPartner/MissedTurn.swift", "guard t.words == 0, t.seconds >= minSeconds else { return false }",
     "guard t.words == 0 else { return false }", "check_turn_gate", False),
    ("missed asks over the learner's words", "EnglishPartner/MissedTurn.swift",
     "guard t.words == 0, t.seconds >= minSeconds else { return false }", "guard t.seconds >= minSeconds else { return false }",
     "check_turn_gate", False),
    ("summary leaves out the missed count", "EnglishPartner/PracticeLog.swift", ".practice, .safety, .missed]", ".practice, .safety]",
     "check_lessons", False),
    # Added with the learner-chosen call length (duolingo_video_call.md 3.5).
    ("call length wraps up when Off", "EnglishPartner/CallLength.swift", "guard s.minutes > 0, !s.wrapped, !s.inLesson, !s.busy, !s.calm else { return false }",
     "guard !s.wrapped, !s.inLesson, !s.busy, !s.calm else { return false }", "check_lessons", False),
    ("call length wraps up mid-sentence", "EnglishPartner/CallLength.swift", "guard s.minutes > 0, !s.wrapped, !s.inLesson, !s.busy, !s.calm else { return false }",
     "guard s.minutes > 0, !s.wrapped, !s.inLesson, !s.calm else { return false }", "check_lessons", False),
    ("call length cuts a lesson short", "EnglishPartner/CallLength.swift", "guard s.minutes > 0, !s.wrapped, !s.inLesson, !s.busy, !s.calm else { return false }",
     "guard s.minutes > 0, !s.wrapped, !s.busy, !s.calm else { return false }", "check_lessons", False),
    ("call length says goodbye again", "EnglishPartner/CallLength.swift", "guard s.minutes > 0, !s.wrapped, !s.inLesson, !s.busy, !s.calm else { return false }",
     "guard s.minutes > 0, !s.inLesson, !s.busy, !s.calm else { return false }", "check_lessons", False),
    ("call length ends a call after a safety reply", "EnglishPartner/CallLength.swift",
     "guard s.minutes > 0, !s.wrapped, !s.inLesson, !s.busy, !s.calm else { return false }",
     "guard s.minutes > 0, !s.wrapped, !s.inLesson, !s.busy else { return false }", "check_lessons", False),
    ("call length wraps up at once", "EnglishPartner/CallLength.swift", "return s.elapsed >= Double(s.minutes) * 60 - lead",
     "return true", "check_lessons", False),
    ("call length keeps an odd stored value", "EnglishPartner/CallLength.swift",
     "static func minutes(_ stored: Int) -> Int { choices.contains(stored) ? stored : 0 }",
     "static func minutes(_ stored: Int) -> Int { stored }", "check_lessons", False),
    # Added with the interview reminder (STATUS "Decisions"; pocketty_learnings.md 4).
    ("reminder set though never turned on", "EnglishPartner/InterviewReminder.swift", "guard let agreed, agreed == goalDay, let day = LearnerProgress.date(fromKey: agreed, calendar: calendar) else { return nil }",
     "guard let goalDay, let day = LearnerProgress.date(fromKey: goalDay, calendar: calendar) else { return nil }", "check_lessons", False),
    ("reminder kept for a changed date", "EnglishPartner/InterviewReminder.swift", "guard let agreed, agreed == goalDay, let day = LearnerProgress.date(fromKey: agreed, calendar: calendar) else { return nil }",
     "guard let agreed, let day = LearnerProgress.date(fromKey: agreed, calendar: calendar) else { return nil }", "check_lessons", False),
    ("reminder set in the past", "EnglishPartner/InterviewReminder.swift", "of: before), evening > now {", "of: before), evening > .distantPast {", "check_lessons", False),
    ("reminder later on the interview day", "EnglishPartner/InterviewReminder.swift", "of: day), morning > now {", "of: day), morning > .distantPast {", "check_lessons", False),
    ("reminder the day after the interview", "EnglishPartner/InterviewReminder.swift", "calendar.date(byAdding: .day, value: -1, to: day)",
     "calendar.date(byAdding: .day, value: 1, to: day)", "check_lessons", False),
    ("reminder names the interview on the lock screen", "EnglishPartner/InterviewReminder.swift", 'static let body = "Time for a quick practice?"',
     'static let body = "Your interview is tomorrow. Time for a quick practice?"', "check_lessons", False),
    ("Forget keeps the reminder", "EnglishPartner/Remembered.swift", "tuneOfferedKey, greetingKey, InterviewReminder.key]",
     "tuneOfferedKey, greetingKey]", "check_lessons", False),
    ("removing the reminder line leaves it on", "EnglishPartner/Remembered.swift",
     "case .reminder: defaults.removeObject(forKey: InterviewReminder.key)", "case .reminder: break", "check_lessons", False),
    ("safety page says Saybol calls the helpline", "EnglishPartner/Safety.swift", " Saybol never calls anyone for you.\"),", "\"),", "check_lessons", False),
    ("safety page promises never to report", "EnglishPartner/Safety.swift", "can read them, scan them or report them. There is no server",
     "can read them or scan them, and we will never report them. There is no server", "check_lessons", False),
    ("safety page says safety replies are never counted", "EnglishPartner/Safety.swift", "aren't saved or sent. The recap leaves",
     "aren't saved, counted or sent. The recap leaves", "check_lessons", False),
    ("What Maya Remembers hides the reminder", "EnglishPartner/Remembered.swift",
     "InterviewReminder.fireDate(agreed: facts.reminderDay,", "InterviewReminder.fireDate(agreed: nil,", "check_lessons", False),
    # Added with the helpline card's line per region (safety_policy_offline.md 3).
    ("helpline card says free for every line", "EnglishPartner/Safety.swift",
     'var hours: String { free ? "Free, any time of day." : "Any time of day." }', 'var hours: String { "Free, any time of day." }',
     "check_lessons", False),
    # Added for learner pacing (TurnPacing.swift; learner_pacing.md), the rows the Mac got on 23 Nov.
    ("TurnPacing.tail always complete", "EnglishPartner/TurnPacing.swift", *early("static func tail(_ text: String) -> Tail {", ".complete"),
     "check_turn_gate", False),
    ("an open ending waits no longer", "EnglishPartner/TurnPacing.swift", "let open = tail != .complete", "let open = false",
     "check_turn_gate", False),
    ("TurnPacing ignores the setting", "EnglishPartner/TurnPacing.swift",
     "step = min(3, patience.step + (beginner ? 1 : 0) + (highStakes ? 1 : 0))", "step = 0", "check_turn_gate", False),
    ("a filler-only turn is answered", T, "return tail == .fillersOnly ? .dropTurn(.fillers) : .endTurn", "return .endTurn",
     "check_turn_gate", False),
    ("a held filler-only turn is answered", T,
     'return TurnPacing.isFillerOnly(c.text.isEmpty ? c.words.joined(separator: " ") : c.text)\n                ? .dropTurn(.fillers) : .endTurn',
     "return .endTurn", "check_turn_gate", False),
    ("a lone filler after her line is an answer", T, " && !TurnPacing.fillers.contains($0) }", " }", "check_turn_gate", False),
    # Added for the interruption rules (TurnGate.swift; interruption_audit.md), the rows the Mac got on 24 Nov.
    ("isBackchannel always false", T, *early("static func isBackchannel(_ words: [String], soFar: Bool = false) -> Bool {", "false"),
     "check_turn_gate", False),
    ("backchannels count as fresh words", T, "let fresh = Self.withoutBackchannels(c.words).filter { !c.mayaWords.contains($0) }",
     "let fresh = c.words.filter { !c.mayaWords.contains($0) }", "check_turn_gate", False),
    ("hasStopPhrase always false", T, *early("static func hasStopPhrase(_ words: [String], mayaWords: Set<String>) -> Bool {", "false"),
     "check_turn_gate", False),
    ("her own stop word echoed back stops her", T,
     "guard words.count >= phrase.count, !phrase.allSatisfy(mayaWords.contains) else { return false }",
     "guard words.count >= phrase.count else { return false }", "check_turn_gate", False),
]

# Mutations a check can't catch yet: name -> "reason (date)". Empty since 9 Oct 2026.
KNOWN_BLIND = {}


def run(cmd, cwd, env):
    """(exit code or "timeout", output) of one check, its whole process group killed after LIMIT seconds."""
    p = subprocess.Popen(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                         start_new_session=True)
    try:
        out, _ = p.communicate(timeout=LIMIT)
        return p.returncode, out
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        out, _ = p.communicate()
        return "timeout", out


def invalid(out):
    return re.search(r":\d+:\d+: error:", out) or "SyntaxError" in out or "IndentationError" in out


def main():
    args = sys.argv[1:]
    todo = MUTATIONS
    if "--quick" in args:
        todo = [m for m in MUTATIONS if m[5]]
    if "--only" in args:
        names = set(args[args.index("--only") + 1].split(","))
        todo = [m for m in MUTATIONS if m[0] in names]
    if "--list" in args:
        for m in todo:
            print(f"{m[0]}  ({m[4]})")
        return 0
    if not todo:
        print("no mutations selected")
        return 2
    work = tempfile.mkdtemp(prefix="mutation-")
    try:
        tree, tmp = os.path.join(work, "tree"), os.path.join(work, "tmp")
        os.makedirs(tmp)
        for part in ("EnglishPartner", "scripts", "tests"):
            shutil.copytree(os.path.join(ROOT, part), os.path.join(tree, part), symlinks=True)
        env = dict(os.environ, TMPDIR=tmp + "/", PYTHONDONTWRITEBYTECODE="1")
        stale = [m[0] for m in todo if open(os.path.join(tree, m[1])).read().count(m[2]) != 1]
        if stale:
            print("STALE (the text to change isn't in the file exactly once): " + ", ".join(stale))
            return 2
        for name in sorted({m[4] for m in todo}):  # every check must pass before it can be trusted to fail
            code, out = run(CHECKS[name], tree, env)
            if code != 0:
                print(f"{name} fails before any mutation (exit {code}):\n{out[-1500:]}")
                return 2
        rows, counts = [], {"KILLED": 0, "SURVIVED": 0, "INVALID": 0}
        print("| # | mutation | check | result |\n|---|---|---|---|", flush=True)
        for n, (name, path, old, new, check, _) in enumerate(todo, 1):
            file = os.path.join(tree, path)
            original = open(file).read()
            with open(file, "w") as f:
                f.write(original.replace(old, new))
            try:
                code, out = run(CHECKS[check], tree, env)
            finally:
                with open(file, "w") as f:
                    f.write(original)
            result = "INVALID" if invalid(out) else "SURVIVED" if code == 0 else "KILLED"
            counts[result] += 1
            detail = " (timeout)" if code == "timeout" else ""
            rows.append((name, result))
            print(f"| {n} | {name} | {check} | {result}{detail} |", flush=True)
        print(f"\nmutations: {counts['KILLED']} killed, {counts['SURVIVED']} survived, {counts['INVALID']} invalid")
        bad = [name for name, result in rows if result != "KILLED" and name not in KNOWN_BLIND]
        for name in bad:
            print(f"NOT KILLED: {name}")
        return 1 if bad else 0
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
