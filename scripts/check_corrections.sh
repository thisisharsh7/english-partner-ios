#!/bin/sh
# Correction quality of the recap's "say it better" lines, with the app's own LessonJudge code:
# Apple's model (if this Mac has Apple Intelligence) and the Qwen GGUFs it can find. Scores
# tests/corrections/sentences.json, heldout.json and fresh.json (lines written after each batch of code
# rules) and spoken.json; every set's verdict counts. A brain that isn't there is a SKIP (exit 77 from the
# harness); no brain at all exits 77, never 0.
# scripts/eval_all.sh runs this together with the coach, repetition and latency checks. Takes a few minutes per brain.
# Pass --baseline for the recap code before this check, --verbose to see every fix.
# Models: $SAYBOL_GGUF_DIR, else ~/laya_models, with the app's file names
# (qwen3-1.7b-q4_k_m.gguf = Basic, qwen3-4b-instruct-2507-q4_k_m.gguf = Smarter).
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/check_corrections"
fw=vendor/llama.xcframework/macos-arm64_x86_64
swiftc -parse-as-library -enable-bare-slash-regex -O -F "$fw" -framework llama -Xlinker -rpath -Xlinker "$PWD/$fw" \
  -o "$out" EnglishPartner/LessonJudge.swift EnglishPartner/Lesson.swift EnglishPartner/LlamaBrain.swift \
  EnglishPartner/Persona.swift EnglishPartner/Brain.swift EnglishPartner/Variety.swift EnglishPartner/Safety.swift tests/corrections/main.swift
set +e
status=0; ran=0
run() {  # run <brain> [flags]: every set; stops at a SKIP (the brain isn't there)
  brain=$1; shift
  for set in sentences heldout fresh spoken; do
    "$out" "tests/corrections/$set.json" "$brain" "$@" > "$out.log" 2>/dev/null; rc=$?
    if [ $rc = 77 ]; then head -1 "$out.log"; return; fi
    ran=1
    sed -n '/^==/,/^| model failures/p' "$out.log"
    if [ $rc = 0 ]; then echo "PASS $set"; else echo "FAIL $set (exit $rc)"; status=1; fi
  done
}
run apple "$@"
found=0
for dir in "$SAYBOL_GGUF_DIR" "$HOME/laya_models"; do
  [ -n "$dir" ] || continue
  if [ -f "$dir/qwen3-1.7b-q4_k_m.gguf" ]; then found=1; run "$dir/qwen3-1.7b-q4_k_m.gguf" --thinking "$@"; fi
  if [ -f "$dir/qwen3-4b-instruct-2507-q4_k_m.gguf" ]; then found=1; run "$dir/qwen3-4b-instruct-2507-q4_k_m.gguf" "$@"; fi
  [ $found = 1 ] && break
done
[ $found = 1 ] || echo "SKIP qwen: no GGUF (set SAYBOL_GGUF_DIR to a folder with the app's model files)"
if [ $ran = 0 ]; then echo "SKIP: no brain to score"; exit 77; fi
exit $status
