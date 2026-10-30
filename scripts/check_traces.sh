#!/bin/sh
# Replays the turn traces in tests/traces/ (or the folders given, each with an expected.json) through today's TurnGate
# and TurnPacing and diffs turn boundaries and drops against expected.json (known_good_references_for_agents.md R2;
# scripts/check_traces.swift). Also checks tests/traces/make_traces.py writes with the app's word list.
#   scripts/check_traces.sh [dir ...]
# Exit: 0 as expected, 1 a difference, 2 bad input, 3 STALE, 77 SKIP (no trace with expectations).
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/check_traces"
swiftc -parse-as-library -o "$out" EnglishPartner/TurnGate.swift EnglishPartner/TurnPacing.swift EnglishPartner/SilenceLadder.swift \
  EnglishPartner/Intent.swift EnglishPartner/TurnTrace.swift scripts/check_traces.swift
want=$("$out" --vocab-hash)
got=$(python3 -c 'import sys; sys.path.insert(0, "tests/traces"); import make_traces; print(make_traces.vocab_hash())')
[ "$want" = "$got" ] || { echo "BAD INPUT: tests/traces/make_traces.py's word list differs from TurnTrace.vocabulary"; exit 2; }
"$out" "$@"
