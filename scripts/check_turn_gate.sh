#!/bin/sh
# Builds and runs the turn gate checks (TV and background voices) on the Mac.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/check_turn_gate"
swiftc -parse-as-library -o "$out" EnglishPartner/TurnGate.swift EnglishPartner/TurnPacing.swift EnglishPartner/SilenceLadder.swift EnglishPartner/MissedTurn.swift EnglishPartner/Intent.swift scripts/check_turn_gate.swift
"$out"
