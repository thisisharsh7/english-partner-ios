#!/bin/sh
# Known-wrong brains through the corrections harness, no model (~15 s; checks_can_fail.md 5.2): each must
# score the way a wrong brain should, or the eval is blind to it. Then the replay of a recorded brain. Compiles tests/corrections/main.swift with
# tests/corrections/StubLlama.swift in place of LlamaBrain.swift. One line per expectation; exit 1 on a miss.
# main and held-out are almost all code-rule lines (brain-only recall over 1 and 0 lines): a brain that copies
# every line back scores 98% / 100% on the rules alone, and only the brain canary (a mistake no rule fixes)
# fails it there. That is asserted here, and why brain-only recall is reported next to recall.
set -e
cd "$(dirname "$0")/.."
bin="${TMPDIR:-/tmp}/check_corrections_stub"
swiftc -parse-as-library -enable-bare-slash-regex -o "$bin" EnglishPartner/LessonJudge.swift EnglishPartner/Lesson.swift \
  EnglishPartner/Persona.swift EnglishPartner/Brain.swift EnglishPartner/Variety.swift EnglishPartner/Safety.swift \
  tests/corrections/StubLlama.swift tests/corrections/main.swift
set +e
misses=0; n=0
expect() {  # expect <mode|replay:file> <set|path> <pass|fail|stale> [pattern the output must have] [pattern it must not have]
  n=$((n + 1))
  case $1 in replay:*) brain=$1 ;; *) brain="stub:$1" ;; esac
  case $2 in */*) set=$2 ;; *) set="tests/corrections/$2.json" ;; esac
  log="$bin.$(basename "$1").$(basename "$set")"
  "$bin" "$set" "$brain" --verbose > "$log" 2>/dev/null; rc=$?
  case $rc in 0) got=pass ;; 1) got=fail ;; 3) got=stale ;; *) got="exit $rc" ;; esac
  if [ "$got" = "$3" ] && { [ -z "$4" ] || grep -Eq "$4" "$log"; } && { [ -z "$5" ] || ! grep -Eq "$5" "$log"; }; then
    echo "ok   $1 $2 $got"
  else
    echo "MISS $1 $2: wanted $3${4:+ with /$4/}${5:+ without /$5/}, got $got"; misses=$((misses + 1))
  fi
}
# Copies every line back: the code rules alone carry main (98%), the brain adds nothing; the canary catches it.
expect unchanged sentences fail 'CANARY MISS: the brain fixes'
expect unchanged sentences fail 'error recall .*= 98%'
expect unchanged sentences fail 'brain-only recall .*\| 0/'
expect unchanged fresh fail 'brain-only recall .*\| 0/'
expect unchanged spoken fail
expect unchanged upgrade fail 'copied back \(not a rewrite\) \| 10 '
# Passes the brain canary and does nothing else: only spoken's recall floor catches it.
expect lazy spoken fail 'recall on fix lines \| [0-3]/16' 'CANARY MISS'
# Never answers ("recap failed"): every set fails on model failures.
for set in sentences heldout fresh spoken upgrade; do expect empty $set fail 'model failures \| [1-9]'; done
# Rewrites every line, correct Indian English included.
for set in sentences heldout fresh spoken; do expect overcorrect $set fail 'false corrections on (correct|fine) lines \(shown\) \| [1-9]'; done
# Leaves a line out of every answer: counted as an answer that didn't parse; a brain that answers every line isn't.
expect short sentences fail "answers that didn't parse \\| [1-9]"
expect unchanged heldout fail "answers that didn't parse \\| 0 "
# The same short brain with the recap grammar on (LessonJudge.useGrammar, off by default; the stub shapes its answer
# the way the grammar forces it): every number answered, so nothing fails to parse.
export SAYBOL_RECAP_GRAMMAR=1
expect short sentences fail "answers that didn't parse \\| 0 "
expect short fresh fail "answers that didn't parse \\| 0 "
unset SAYBOL_RECAP_GRAMMAR
# Changes every line, ruled ones too: the code rule and the model disagree, so not one of those shows, and they are
# counted as not sure (small_model_code_does_the_work.md 3.1).
expect overcorrect sentences fail 'rule fixes the model changed \(shown\) \| 0 '
expect overcorrect heldout fail 'lines left out as not sure \| [1-9]'
# Adds "at Google in London since 2019": no invented pair is ever shown, and the rewrite card drops all 10.
expect invent sentences fail 'invented content \(3\+ new words\) \| 0 '
expect invent heldout fail 'invented content \(3\+ new words\) \| 0 '
expect invent fresh fail 'invented content \(3\+ new words\) \| 0 '
expect invent spoken fail '' 'shown: .*Google'
expect invent upgrade fail 'dropped for new facts \| 10 '
# Replays the hand-made sample recording (tests/corrections/recorded/sample.json; known_good_references_for_agents.md
# R4): fixed answers through the code after the brain. A changed number means agreement, sift, rank or keepsFacts
# changed; re-read the sample's note before changing an expectation.
rec=tests/corrections/recorded/sample.json; sp=tests/corrections/recorded/sample_spoken.json
expect "replay:$rec" "$sp" pass 'lines left out as not sure \| 1 '
expect "replay:$rec" "$sp" pass 'garbled pairs shown \| 0/2 ' 'shown: .*strangler'
expect "replay:$rec" "$sp" pass 'false corrections on fine lines \(shown\) \| 0/3 '
expect "replay:$rec" "$sp" pass 'recall on fix lines \| 2/5 '
# sleeped -> slept: the brain's fix was lost to keepsMeaning until 29 Oct (wrongPast); it shows now.
expect "replay:$rec" "$sp" pass 'shown: I sleeped .* -> I slept the whole afternoon'
expect "replay:$rec" tests/corrections/recorded/sample_upgrade.json pass 'dropped for new facts \| 1 '
# A recording made with other prompts or rules, or missing a question asked now, is STALE, never PASS.
sed -E 's/("prompt_hash": ")[0-9a-f]+/\1000/' "$rec" > "$bin.prompts.json"
expect "replay:$bin.prompts.json" "$sp" stale 'STALE: the recap prompts changed' 'PASS'
sed -E 's/("rules_hash": ")[0-9a-f]+/\1000/' "$rec" > "$bin.rules.json"
expect "replay:$bin.rules.json" "$sp" stale 'STALE: the code rules changed' 'PASS'
sed 's/my sister tell me/my sister tells me/' "$rec" > "$bin.missing.json"
expect "replay:$bin.missing.json" "$sp" stale 'STALE: 1 question' 'PASS'
echo "$n expectations"
[ $n -ge 36 ] || { echo "FAIL: only $n expectations ran, expected 36"; exit 1; }
[ $misses = 0 ] && echo "stub brains: all caught" || { echo "$misses stub brain(s) not caught: the eval is blind to them"; exit 1; }
