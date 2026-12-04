#!/bin/sh
# Builds and runs the lesson logic checks on the Mac (no phone or simulator needed).
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/check_lessons"
swiftc -parse-as-library -enable-bare-slash-regex -o "$out" EnglishPartner/Lesson.swift EnglishPartner/Recap.swift EnglishPartner/Progress.swift EnglishPartner/Brain.swift EnglishPartner/Persona.swift EnglishPartner/Variety.swift EnglishPartner/PracticeLog.swift EnglishPartner/RecapCache.swift EnglishPartner/RecapAhead.swift EnglishPartner/SpeechLocale.swift EnglishPartner/Safety.swift EnglishPartner/LevelGate.swift EnglishPartner/Remembered.swift EnglishPartner/NameRepair.swift EnglishPartner/Intent.swift EnglishPartner/Coach.swift EnglishPartner/BrainPick.swift EnglishPartner/CallLength.swift EnglishPartner/InterviewReminder.swift scripts/check_lessons.swift
"$out" EnglishPartner/Lessons/lessons.json
