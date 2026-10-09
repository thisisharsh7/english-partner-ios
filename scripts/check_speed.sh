#!/bin/sh
# Builds and runs the speaking speed checks ("slow down" / "speak faster" matching) on the Mac.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/check_speed"
swiftc -parse-as-library -o "$out" EnglishPartner/SpeakingSpeed.swift EnglishPartner/Intent.swift scripts/check_speed.swift
"$out"
