#!/bin/sh
# Records one brain's raw recap answers on the labelled sets (known_good_references_for_agents.md R4) into
# tests/corrections/recorded/<brain>.json, or replays such a recording with no model.
#   scripts/record_recap.sh <apple|basic|smarter> [set ...]           record (needs the model; sets default to all 5)
#   scripts/record_recap.sh --replay <brain|file.json> [set ...]      replay through the stub harness, no model
# Recording runs the corrections harness (tests/corrections/main.swift) with --record: every question the recap
# asks (numbered lists, upgrade answers, the canaries) and the brain's answer, as Qwen's text or Apple's lines,
# plus the commit and two hashes (the recap prompts, the code rules' fixes of every line). The labelled sets are
# made-up text, so the file is safe to commit. Re-record after a prompt or rule change: a replay then prints
# STALE (exit 3), never PASS. Run one model at a time on the 8 GB Mac; Apple's model can hang for an hour.
# Models: $SAYBOL_GGUF_DIR, else ~/laya_models, with the app's file names (as scripts/eval_all.sh).
set -e
cd "$(dirname "$0")/.."
replay=0
[ "$1" = --replay ] && { replay=1; shift; }
[ -n "$1" ] || { echo "usage: scripts/record_recap.sh [--replay] <apple|basic|smarter|file.json> [set ...]"; exit 2; }
brain=$1; shift
sets=${*:-sentences heldout fresh spoken upgrade}
bin="${TMPDIR:-/tmp}/record_recap"
app="EnglishPartner/LessonJudge.swift EnglishPartner/Lesson.swift EnglishPartner/Persona.swift EnglishPartner/Brain.swift EnglishPartner/Variety.swift EnglishPartner/Safety.swift"

if [ $replay = 1 ]; then
  case $brain in *.json) file=$brain ;; *) file=tests/corrections/recorded/$brain.json ;; esac
  # shellcheck disable=SC2086
  swiftc -parse-as-library -enable-bare-slash-regex -o "$bin.replay" $app tests/corrections/StubLlama.swift tests/corrections/main.swift
  rc=0
  for set in $sets; do
    case $set in */*) path=$set ;; *) path=tests/corrections/$set.json ;; esac
    "$bin.replay" "$path" "replay:$file" --verbose > "$bin.$(basename "$path").txt" 2>&1 && r=0 || r=$?
    [ $r = 0 ] || rc=1
    echo "$set: $(grep -E '^(PASS|FAIL|STALE|BAD INPUT)' "$bin.$(basename "$path").txt" | tail -1) (output: $bin.$(basename "$path").txt)"
  done
  exit $rc
fi

fw=vendor/llama.xcframework/macos-arm64_x86_64
gguf=""
for dir in "$SAYBOL_GGUF_DIR" "$HOME/laya_models"; do
  [ -n "$dir" ] && ls "$dir"/qwen3-*.gguf >/dev/null 2>&1 && { gguf=$dir; break; }
done
case $brain in
  apple) model=apple; flags="" ;;
  basic) model="$gguf/qwen3-1.7b-q4_k_m.gguf"; flags="--thinking" ;;
  smarter) model="$gguf/qwen3-4b-instruct-2507-q4_k_m.gguf"; flags="" ;;
  *) echo "unknown brain $brain"; exit 2 ;;
esac
[ $brain = apple ] || [ -f "$model" ] || { echo "SKIP: no GGUF for $brain (set SAYBOL_GGUF_DIR)"; exit 77; }
# shellcheck disable=SC2086
xcrun swiftc -swift-version 5 -O -enable-bare-slash-regex -parse-as-library -F "$fw" -framework llama \
  -Xlinker -rpath -Xlinker "$PWD/$fw" -o "$bin" $app EnglishPartner/LlamaBrain.swift tests/corrections/main.swift
out=tests/corrections/recorded/$brain.json
commit=$(git rev-parse --short HEAD)$(git diff --quiet HEAD -- EnglishPartner tests/corrections || echo "+changes")
for set in $sets; do
  echo "== $brain $set"
  # The harness's own verdict doesn't stop the recording; a failed model call is recorded as missing.
  # shellcheck disable=SC2086
  SAYBOL_COMMIT=$commit "$bin" "tests/corrections/$set.json" "$model" $flags --record "$out" | tail -3 || true
done
echo "recorded in $out; read it before committing (text from the labelled sets only)"
