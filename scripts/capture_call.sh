#!/bin/bash
# Capture one real call from the iPhone into ~/saybol_eval/calls/<date>-<label>/ (known_good_references_for_agents.md R1).
#
#   scripts/capture_call.sh <label> ["note line 1" "note line 2"]
#
# <label>: good, or bad-<symptom> (letters, digits and dashes), e.g. bad-missed-first-words.
# Launches Saybol with its console attached (each line timestamped as it arrives, seconds since the start),
# you make the call, end it in the app, wait for the recap, then press Ctrl+C here. It then copies
# practice_log.json and progress.json from the app's container, and each turn trace the console names
# ("trace: <file>", Debug builds only; numbers only) into traces/, records the commit and build, and takes two
# lines of notes (what you did, what went wrong), from the arguments or asked for here. A trace's expected.json
# (scripts/check_traces.sh <folder>/traces) is written by hand afterwards, from what should have happened.
#
# The folder holds your own words: it is private, outside every repo, never committed or uploaded.
# Exit: 0 captured, 1 captured with something missing, 2 usage, 3 phone not reachable, 4 phone locked,
# 5 the app didn't launch. SAYBOL_EVAL (default ~/saybol_eval) and SAYBOL_DEVICECTL (default "xcrun devicectl")
# are for scripts/check_call_summary.py, which runs this against a fake devicectl.
set -u

DEVICE=00008140-000878A93CDB801C
BUNDLE=com.thisisharsh7.saybol
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
EVAL="${SAYBOL_EVAL:-$HOME/saybol_eval}"
DEVICECTL="${SAYBOL_DEVICECTL:-xcrun devicectl}"

label="${1:-}"
if [[ ! "$label" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
  echo "usage: scripts/capture_call.sh <label> [\"note line 1\" \"note line 2\"]   (label: good or bad-<symptom>)" >&2
  exit 2
fi

dir="$EVAL/calls/$(date +%F)-$label"
n=2
while [ -e "$dir" ]; do dir="$EVAL/calls/$(date +%F)-$label-$n"; n=$((n + 1)); done
mkdir -p "$EVAL/calls" || exit 2
if git -C "$EVAL/calls" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "capture_call: $EVAL/calls is inside a git repo; call captures must stay out of every repo" >&2
  exit 2
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Reachable and unlocked? lockState answers in a second or two; a phone that isn't there times out.
$DEVICECTL device info lockState --device "$DEVICE" --timeout 20 --quiet --json-output "$tmp/lock.json" >"$tmp/lock.out" 2>&1
state=$(python3 - "$tmp/lock.json" <<'EOF'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except (OSError, ValueError):
    print("unreachable"); sys.exit()
r = d.get("result") or {}
if d.get("info", {}).get("outcome") != "success" or not r:
    print("unreachable")
elif r.get("passcodeRequired") is True:
    print("locked")
else:
    print("ok")
EOF
)
if [ "$state" = unreachable ]; then
  echo "capture_call: the iPhone ($DEVICE) isn't reachable. Connect it by USB (or the same Wi-Fi with" >&2
  echo "  wireless debugging on), unlock it, and run this again. devicectl said:" >&2
  sed 's/^/    /' "$tmp/lock.out" | tail -3 >&2
  exit 3
fi
if [ "$state" = locked ]; then
  echo "capture_call: the iPhone is locked. Unlock it, keep it unlocked, and run this again." >&2
  exit 4
fi

mkdir -p "$dir" && chmod 700 "$dir" || exit 2
started=$(date -Iseconds)
{
  echo "captured: $started"
  echo "platform: ios"
  echo "commit: $(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)$(git -C "$ROOT" diff --quiet HEAD 2>/dev/null || echo ' (uncommitted changes)')"
  echo "subject: $(git -C "$ROOT" log -1 --format=%s 2>/dev/null)"
  echo "project: version $(sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' "$ROOT/project.yml"), build $(sed -n 's/.*CURRENT_PROJECT_VERSION: "\(.*\)"/\1/p' "$ROOT/project.yml")"
} >"$dir/build.txt"
if $DEVICECTL device info apps --device "$DEVICE" --bundle-id "$BUNDLE" --timeout 20 --quiet --json-output "$tmp/apps.json" >/dev/null 2>&1; then
  python3 - "$tmp/apps.json" >>"$dir/build.txt" <<'EOF'
import json, sys
apps = (json.load(open(sys.argv[1])).get("result") or {}).get("apps") or [{}]
print(f"installed: version {apps[0].get('version', '?')}, build {apps[0].get('bundleVersion', '?')}")
EOF
fi

echo "Saving to $dir"
echo "Make the call. When it's over, end it in the app, wait for the recap, then press Ctrl+C here."
# Ctrl+C reaches devicectl (which passes it to the app); this script and the timestamper keep going.
trap 'stopped=1' INT
stopped=0
$DEVICECTL device process launch --console --terminate-existing --device "$DEVICE" "$BUNDLE" 2>&1 \
  | python3 -u -c '
import signal, sys, time
signal.signal(signal.SIGINT, signal.SIG_IGN)
t0 = time.monotonic()
out = open(sys.argv[1], "w", buffering=1)
out.write("# console of %s, each line +seconds since the capture started\n" % sys.argv[2])
for line in sys.stdin:
    stamped = "+%.3f %s" % (time.monotonic() - t0, line)
    out.write(stamped)
    sys.stdout.write(stamped)
' "$dir/console.log" "$started"
launch=${PIPESTATUS[0]}
trap - INT

if [ "$stopped" = 0 ] && [ "$launch" != 0 ]; then
  if grep -qi "lock" "$dir/console.log"; then
    echo "capture_call: the app didn't launch: the iPhone is locked. Unlock it and run this again." >&2
  else
    echo "capture_call: the app didn't launch (devicectl exit $launch):" >&2
    tail -3 "$dir/console.log" | sed 's/^/    /' >&2
  fi
  echo "  (partial capture left in $dir)" >&2
  exit 5
fi

missing=0
for f in practice_log.json progress.json; do
  if ! $DEVICECTL device copy from --device "$DEVICE" --domain-type appDataContainer --domain-identifier "$BUNDLE" \
      --source "Library/Application Support/$f" --destination "$dir/$f" --timeout 30 --quiet >"$tmp/copy.out" 2>&1 \
      || [ ! -s "$dir/$f" ]; then
    echo "capture_call: couldn't copy $f from the app's container (is the phone still unlocked?)" >&2
    missing=1
  fi
done

# Debug builds write a turn trace per call (TurnTrace.swift) and print its name; Release builds have none.
traces=$(sed -n 's/^+[0-9.]* trace: \([A-Za-z0-9._-]*\.jsonl\)$/\1/p' "$dir/console.log")
for t in $traces; do
  mkdir -p "$dir/traces"
  if ! $DEVICECTL device copy from --device "$DEVICE" --domain-type appDataContainer --domain-identifier "$BUNDLE" \
      --source "Library/Application Support/traces/$t" --destination "$dir/traces/$t" --timeout 30 --quiet >"$tmp/copy.out" 2>&1 \
      || [ ! -s "$dir/traces/$t" ]; then
    echo "capture_call: couldn't copy the turn trace $t from the app's container" >&2
    missing=1
  fi
done
[ -n "$traces" ] || echo "(no turn trace: a Release build, or the call never listened)"

if [ $# -ge 3 ]; then
  printf '%s\n%s\n' "$2" "$3" >"$dir/notes.txt"
elif [ $# -eq 2 ]; then
  printf '%s\n' "$2" >"$dir/notes.txt"
elif [ -t 0 ]; then
  read -r -p "What did you do in this call? " what
  read -r -p "What went wrong (or 'nothing')? " wrong
  printf '%s\n%s\n' "$what" "$wrong" >"$dir/notes.txt"
else
  echo "(no notes given)" >"$dir/notes.txt"
fi

python3 "$ROOT/scripts/call_summary.py" "$dir"
echo "Saved in $dir (private: never commit or upload it)."
exit $missing
