#!/bin/sh
# Speed budget on the Mac (speed_budget.md): per turn time to the first spoken piece and the brains'
# own "timing:" lines (first token, tok/s) over an 8-turn free-talk call, a lesson switch, and the
# recap for 6 and 12 lines. Apple's model if this Mac has Apple Intelligence, then the Qwen GGUFs it
# finds ($SAYBOL_GGUF_DIR, else ~/laya_models, app file names). Mac numbers are not iPhone numbers,
# and a busy or swapping Mac skews them badly: close other apps and run twice.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/bench_latency"
fw=vendor/llama.xcframework/macos-arm64_x86_64
swiftc -enable-bare-slash-regex -O -F "$fw" -framework llama -Xlinker -rpath -Xlinker "$PWD/$fw" \
  -o "$out" EnglishPartner/LessonJudge.swift EnglishPartner/Lesson.swift EnglishPartner/LlamaBrain.swift \
  EnglishPartner/Persona.swift EnglishPartner/Brain.swift EnglishPartner/Variety.swift EnglishPartner/Safety.swift tests/latency/main.swift
show() { grep -E "RESULT|timing:|SKIP|error"; }
echo "== apple"; "$out" apple 2>/dev/null | show
for dir in "$SAYBOL_GGUF_DIR" "$HOME/laya_models"; do
  [ -n "$dir" ] || continue
  [ -f "$dir/qwen3-1.7b-q4_k_m.gguf" ] && { echo "== basic (qwen3-1.7b)"; "$out" "$dir/qwen3-1.7b-q4_k_m.gguf" --thinking --ctx 2048 2>/dev/null | show; }
  [ -f "$dir/qwen3-4b-instruct-2507-q4_k_m.gguf" ] && { echo "== smarter (qwen3-4b)"; "$out" "$dir/qwen3-4b-instruct-2507-q4_k_m.gguf" 2>/dev/null | show; }
  ls "$dir"/qwen3-*.gguf >/dev/null 2>&1 && break
done
exit 0
