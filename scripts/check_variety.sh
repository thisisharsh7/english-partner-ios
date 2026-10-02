#!/bin/sh
# Builds and runs the free-talk variety checks (repeated questions, topic rotation, greetings) on the Mac.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/check_variety"
swiftc -parse-as-library -enable-bare-slash-regex -o "$out" EnglishPartner/Variety.swift EnglishPartner/Persona.swift EnglishPartner/Lesson.swift scripts/check_variety.swift
"$out"
