#!/bin/sh
# One command for the brains' quality on this Mac: the logic checks, then for each brain that is here
# (Apple's model if this Mac has Apple Intelligence; Basic and Smarter if their GGUFs are found) the
# corrections test (main, held-out, fresh and spoken), the coach test, the repetition calls (also with goal=jobInterview) and
# (full mode) the latency bench, all compiled from the app's own files. Prints one table (tests/eval/summary.py).
#   scripts/eval_all.sh [--quick] [--only apple,basic,smarter] [--out DIR]
#   --quick  1 coach sample per prompt and 12 turns per scripted call, no latency bench (8 GB Macs)
# Models: $SAYBOL_GGUF_DIR, else ~/laya_models, with the app's file names. Runs one model at a time
# and waits for memory_pressure to show 20% free before each run (skips the step after 10 minutes).
# Takes ~30 min quick, over an hour full, mostly Apple's model (slow on a Mac).
set -e
cd "$(dirname "$0")/.."
quick=0; only=apple,basic,smarter; out=""
while [ $# -gt 0 ]; do
  case $1 in
    --quick) quick=1 ;;
    --only) only=$2; shift ;;
    --out) out=$2; shift ;;
    *) echo "usage: scripts/eval_all.sh [--quick] [--only apple,basic,smarter] [--out DIR]"; exit 2 ;;
  esac
  shift
done
out=${out:-${TMPDIR:-/tmp}/eval_all/$(date +%Y%m%d-%H%M%S)}
mkdir -p "$out"
bin="${TMPDIR:-/tmp}/eval_all_bin"; mkdir -p "$bin"
fw=vendor/llama.xcframework/macos-arm64_x86_64
app="EnglishPartner/Lesson.swift EnglishPartner/LlamaBrain.swift EnglishPartner/Persona.swift EnglishPartner/Brain.swift EnglishPartner/Variety.swift EnglishPartner/Safety.swift"
echo "results: $out"

# Logic checks (no model).
: > "$out/logic.txt"
logic() {  # logic <name> <command...>
  name=$1; shift
  if "$@" > "$out/logic.$name.log" 2>&1; then echo "$name PASS" >> "$out/logic.txt"; else echo "$name FAIL" >> "$out/logic.txt"; fi
}
logic check_lessons scripts/check_lessons.sh
logic check_turn_gate scripts/check_turn_gate.sh
logic check_speed scripts/check_speed.sh
logic check_variety scripts/check_variety.sh
logic check_judge scripts/check_judge.sh
logic hints_check sh -c "xcrun swiftc -swift-version 5 -enable-bare-slash-regex -parse-as-library -o '$bin/hints_check' tests/hints_check/main.swift EnglishPartner/Hints.swift EnglishPartner/Safety.swift EnglishPartner/Brain.swift EnglishPartner/Persona.swift EnglishPartner/Lesson.swift EnglishPartner/Variety.swift && '$bin/hints_check'"
cat "$out/logic.txt"

# Harnesses, against the app's own code.
build() {  # build <name> <sources> [extra flags]: the app's brain files plus <sources>
  name=$1; main=$2; shift 2
  # shellcheck disable=SC2086
  xcrun swiftc -swift-version 5 -O -enable-bare-slash-regex "$@" -F "$fw" -framework llama -Xlinker -rpath -Xlinker "$PWD/$fw" \
    -o "$bin/$name" $app $main
}
# The corrections and latency harnesses stand in for CallEngine; LessonJudge needs it.
build corrections "EnglishPartner/LessonJudge.swift tests/corrections/main.swift" -parse-as-library
build coach tests/coach/main.swift -parse-as-library
build rep tests/repetition/main.swift -parse-as-library
build latency "EnglishPartner/LessonJudge.swift tests/latency/main.swift"

gguf=""
for dir in "$SAYBOL_GGUF_DIR" "$HOME/laya_models"; do
  [ -n "$dir" ] && ls "$dir"/qwen3-*.gguf >/dev/null 2>&1 && { gguf=$dir; break; }
done

# Waits until at least 20% of memory is free (10 minutes at most).
roomy() {
  for _ in $(seq 40); do
    free=$(memory_pressure 2>/dev/null | awk '/free percentage/ {gsub("%", "", $5); print $5}')
    [ -n "$free" ] && [ "$free" -ge 20 ] && return 0
    echo "  waiting for memory (${free:-?}% free)"; sleep 15
  done
  return 1
}
step() {  # step <brain> <label> <command...>: one model run, output to $out/<brain>.<label>
  brain=$1; label=$2; shift 2
  if ! roomy; then echo "$label: not enough free memory" >> "$out/$brain.skip"; echo "  SKIP $label (memory)"; return; fi
  echo "  $label"
  "$@" > "$out/$brain.$label" 2>/dev/null || true
}

coach_samples=2; turns=24
[ $quick = 1 ] && { coach_samples=1; turns=12; }
for brain in apple basic smarter; do
  case ",$only," in *",$brain,"*) ;; *) continue ;; esac
  case $brain in
    apple) model=apple; flags="" ;;
    basic) model="$gguf/qwen3-1.7b-q4_k_m.gguf"; flags="--thinking" ;;
    smarter) model="$gguf/qwen3-4b-instruct-2507-q4_k_m.gguf"; flags="" ;;
  esac
  if [ $brain != apple ] && [ ! -f "$model" ]; then
    echo "no GGUF (set SAYBOL_GGUF_DIR)" > "$out/$brain.skip"; echo "== $brain: SKIP (no GGUF)"; continue
  fi
  echo "== $brain"
  # shellcheck disable=SC2086
  step $brain corr_main.txt "$bin/corrections" tests/corrections/sentences.json "$model" $flags --verbose
  if grep -q "^SKIP" "$out/$brain.corr_main.txt" 2>/dev/null; then
    head -1 "$out/$brain.corr_main.txt" > "$out/$brain.skip"; rm -f "$out/$brain.corr_main.txt"; echo "  SKIP (not available)"; continue
  fi
  # shellcheck disable=SC2086
  step $brain corr_heldout.txt "$bin/corrections" tests/corrections/heldout.json "$model" $flags --verbose
  # shellcheck disable=SC2086
  step $brain corr_fresh.txt "$bin/corrections" tests/corrections/fresh.json "$model" $flags --verbose
  # shellcheck disable=SC2086
  step $brain corr_spoken.txt "$bin/corrections" tests/corrections/spoken.json "$model" $flags --verbose
  # shellcheck disable=SC2086
  step $brain corr_upgrade.txt "$bin/corrections" tests/corrections/upgrade.json "$model" $flags --verbose
  # shellcheck disable=SC2086
  step $brain coach.tsv "$bin/coach" EnglishPartner/Lessons/lessons.json "$model" $flags $coach_samples
  # shellcheck disable=SC2086
  step $brain rep.tsv "$bin/rep" x "$model" $flags conv=A,B,C turns=$turns
  # The same with an interview goal (goal_carryover.md), and the goal probes with and without it.
  # shellcheck disable=SC2086
  step $brain coach_goal.tsv "$bin/coach" EnglishPartner/Lessons/lessons.json "$model" $flags goal=jobInterview $coach_samples
  # shellcheck disable=SC2086
  step $brain rep_goal.tsv "$bin/rep" x "$model" $flags conv=A,B,C,G turns=$turns goal=jobInterview
  # shellcheck disable=SC2086
  step $brain rep_probe.tsv "$bin/rep" x "$model" $flags conv=G
  if [ $quick = 0 ]; then
    ctx=""; [ $brain = basic ] && ctx="--ctx 2048"
    # shellcheck disable=SC2086
    step $brain latency.txt "$bin/latency" "$model" $flags $ctx
  fi
done

python3 tests/eval/summary.py "$out" | tee "$out/summary.md"
