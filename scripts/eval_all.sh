#!/bin/sh
# One command for the brains' quality on this Mac: the logic checks, then for each brain that is here
# (Apple's model if this Mac has Apple Intelligence; Basic and Smarter if their GGUFs are found) the
# corrections test (main, held-out, fresh and spoken), the coach test, the repetition calls (also with goal=jobInterview) and
# (full mode) the latency bench, all compiled from the app's own files. Prints one table (tests/eval/summary.py)
# and each brain's numbers against the last trusted run in tests/eval/baseline/<brain>.txt (better / worse).
#   scripts/eval_all.sh [--quick] [--only apple,basic,smarter] [--out DIR] [--allow-skip]
#   --quick  1 coach sample per prompt and 12 turns per scripted call, no latency bench (8 GB Macs)
#   --allow-skip  skipped steps don't make the run fail (exit 3); for a Mac without the GGUFs
# Every step runs under a watchdog (logic 5 min, model steps $SAYBOL_STEP_SECS, default 30 min) and gets
# PASS / FAIL / SKIP / TIMEOUT from its exit code (0 / other / 77 / killed), in logic.txt and steps.txt;
# stderr is kept next to the output (.err). summary.py ends with a RESULT line; this script exits with its
# code: 0 all passed, 1 anything failed or timed out, 3 something was skipped (a skip is not a pass).
# Models: $SAYBOL_GGUF_DIR, else ~/laya_models, with the app's file names. Runs one model at a time
# and waits for memory_pressure to show 20% free before each run (skips the step after 10 minutes).
# Takes ~30 min quick, over an hour full, mostly Apple's model (slow on a Mac).
set -e
cd "$(dirname "$0")/.."
quick=0; only=apple,basic,smarter; out=""; allow=""
while [ $# -gt 0 ]; do
  case $1 in
    --quick) quick=1 ;;
    --only) only=$2; shift ;;
    --out) out=$2; shift ;;
    --allow-skip) allow=--allow-skip ;;
    *) echo "usage: scripts/eval_all.sh [--quick] [--only apple,basic,smarter] [--out DIR] [--allow-skip]"; exit 2 ;;
  esac
  shift
done
out=${out:-${TMPDIR:-/tmp}/eval_all/$(date +%Y%m%d-%H%M%S)}
mkdir -p "$out"
bin="${TMPDIR:-/tmp}/eval_all_bin"; mkdir -p "$bin"
fw=vendor/llama.xcframework/macos-arm64_x86_64
app="EnglishPartner/Lesson.swift EnglishPartner/LlamaBrain.swift EnglishPartner/Persona.swift EnglishPartner/Brain.swift EnglishPartner/Variety.swift EnglishPartner/Safety.swift"
echo "results: $out"

# watch <seconds> <command...>: runs the command in its own process group and kills the whole group after
# <seconds> (exit 124); macOS has no timeout(1), and the Apple model's steps can hang for an hour.
watch() {
  perl -e 'my $t = shift; my $pid = fork; if ($pid == 0) { setpgrp(0, 0); exec @ARGV or exit 127 }
    $SIG{ALRM} = sub { kill "KILL", -$pid; waitpid $pid, 0; exit 124 }; alarm $t; waitpid $pid, 0;
    exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "$@"
}
verdict() {  # verdict <exit code>
  case $1 in 0) echo PASS ;; 77) echo SKIP ;; 124) echo TIMEOUT ;; *) echo FAIL ;; esac
}

# Logic checks (no model).
: > "$out/logic.txt"; : > "$out/steps.txt"
logic() {  # logic <name> <command...>
  name=$1; shift
  watch 300 "$@" > "$out/logic.$name.log" 2>&1 && rc=0 || rc=$?
  echo "$name $(verdict $rc)" >> "$out/logic.txt"
}
logic check_lessons scripts/check_lessons.sh
logic check_turn_gate scripts/check_turn_gate.sh
logic check_speed scripts/check_speed.sh
logic check_variety scripts/check_variety.sh
logic check_judge scripts/check_judge.sh
logic check_corrections_stub scripts/check_corrections_stub.sh
logic check_summary python3 tests/eval/check_summary.py
logic check_pins python3 scripts/check_pins.py
logic check_call_summary python3 scripts/check_call_summary.py
# The checks above must catch a broken app: 9 mutations in a temp copy, each must fail its check (~2 min).
logic mutation_check python3 scripts/mutation_check.py --quick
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
secs=${SAYBOL_STEP_SECS:-1800}
step() {  # step <brain> <label> <command...>: one model run, output to $out/<brain>.<label>, stderr to .err
  brain=$1; label=$2; shift 2
  if grep -q "^$brain .* TIMEOUT" "$out/steps.txt"; then
    echo "$brain $label SKIP" >> "$out/steps.txt"; echo "  SKIP $label (an earlier step timed out)"; return
  fi
  if ! roomy; then echo "$label: not enough free memory" >> "$out/$brain.skip"; echo "$brain $label SKIP" >> "$out/steps.txt"; echo "  SKIP $label (memory)"; return; fi
  echo "  $label"
  watch "$secs" "$@" > "$out/$brain.$label" 2> "$out/$brain.$label.err" && rc=0 || rc=$?
  r=$(verdict $rc); echo "$brain $label $r" >> "$out/steps.txt"
  [ "$r" = PASS ] || echo "  $r $label (exit $rc)"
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
    echo "no GGUF (set SAYBOL_GGUF_DIR)" > "$out/$brain.skip"; echo "$brain all SKIP" >> "$out/steps.txt"
    echo "== $brain: SKIP (no GGUF)"; continue
  fi
  echo "== $brain"
  # shellcheck disable=SC2086
  step $brain corr_main.txt "$bin/corrections" tests/corrections/sentences.json "$model" $flags --verbose
  if grep -q "^$brain corr_main.txt SKIP" "$out/steps.txt"; then
    head -1 "$out/$brain.corr_main.txt" > "$out/$brain.skip"; echo "  SKIP (not available)"; continue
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

python3 tests/eval/summary.py "$out" $allow --against tests/eval/baseline > "$out/summary.md" && rc=0 || rc=$?
cat "$out/summary.md"
exit $rc
