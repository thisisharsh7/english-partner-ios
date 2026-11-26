#!/bin/sh
# Builds and runs the model-free LessonJudge checks (word list, review with stub brains) on the Mac.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/check_judge"
swiftc -parse-as-library -enable-bare-slash-regex -o "$out" EnglishPartner/LessonJudge.swift EnglishPartner/Lesson.swift \
  EnglishPartner/Persona.swift EnglishPartner/Brain.swift EnglishPartner/Variety.swift EnglishPartner/Safety.swift \
  EnglishPartner/RecapAhead.swift tests/corrections/StubLlama.swift tests/judge_check/main.swift
"$out"
