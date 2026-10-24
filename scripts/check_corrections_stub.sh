#!/bin/sh
# Known-wrong brains through the corrections harness, no model (~15 s; checks_can_fail.md 5.2): each must
# score the way a wrong brain should, or the eval is blind to it. Compiles tests/corrections/main.swift with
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
expect() {  # expect <mode> <set> <pass|fail> [pattern the output must have] [pattern it must not have]
  n=$((n + 1))
  log="$bin.$1.$2"
  "$bin" "tests/corrections/$2.json" "stub:$1" --verbose > "$log" 2>/dev/null; rc=$?
  case $rc in 0) got=pass ;; 1) got=fail ;; *) got="exit $rc" ;; esac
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
echo "$n expectations"
[ $n -ge 25 ] || { echo "FAIL: only $n expectations ran, expected 25"; exit 1; }
[ $misses = 0 ] && echo "stub brains: all caught" || { echo "$misses stub brain(s) not caught: the eval is blind to them"; exit 1; }
