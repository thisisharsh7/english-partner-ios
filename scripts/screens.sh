#!/bin/bash
# Screenshots of the Debug test screens on the iPhone (known_good_references_for_agents.md R3).
#
#   scripts/screens.sh [--no-build] [name ...]
#
# Builds and installs a Debug build (skip with --no-build when the installed one is current), then launches each
# `-saybolFixture <name>` screen (all of Fixture.swift's names, or the ones given), waits for the avatar to stop on
# one frame and saves `devicectl device capture screenshot` as design/screens/<name>.png. The app is dark only
# (ContentView's preferredColorScheme), so each screen has one picture, whatever the phone's appearance.
#
# The pictures show made-up fixture data only. Don't commit them yourself: the owner approves a reference image.
# Exit: 0 every screen saved, 1 a screen failed, 2 usage or build failed, 3 phone not reachable, 4 phone locked.
# SCREENS_OUT (default design/screens), SCREENS_WAIT (seconds after launch, default 8) and SAYBOL_DEVICECTL
# (default "xcrun devicectl") are for scripts/check_screens.py, which runs this against a fake devicectl.
set -u

DEVICE=00008140-000878A93CDB801C
BUNDLE=com.thisisharsh7.saybol
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${SCREENS_OUT:-$ROOT/design/screens}"
WAIT="${SCREENS_WAIT:-8}"
DEVICECTL="${SAYBOL_DEVICECTL:-xcrun devicectl}"

usage() { sed -n '2,15s/^# \{0,1\}//p' "$0"; }

# Fixture.swift's names: `case start` or `case startReturning = "start-returning"` inside the enum.
all=$(sed -n 's/^    case \([a-zA-Z]*\)\( = "\([a-z-]*\)"\)\{0,1\} *\(\/\/.*\)\{0,1\}$/\1 \3/p' "$ROOT/EnglishPartner/Fixture.swift" \
  | awk '{ print ($2 == "" ? $1 : $2) }')

build=1
names=()
for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    --no-build) build=0 ;;
    -*) echo "screens: unknown option $arg" >&2; usage >&2; exit 2 ;;
    *)
      if ! grep -qx -- "$arg" <<<"$all"; then
        echo "screens: no fixture $arg; one of: $(echo $all)" >&2
        exit 2
      fi
      names+=("$arg") ;;
  esac
done
[ ${#names[@]} -eq 0 ] && names=($all)
if [ ${#names[@]} -eq 0 ]; then
  echo "screens: no fixture names found in EnglishPartner/Fixture.swift" >&2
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
  echo "screens: the iPhone ($DEVICE) isn't reachable. Connect it by USB (or the same Wi-Fi with" >&2
  echo "  wireless debugging on), unlock it, and run this again. devicectl said:" >&2
  { grep -m1 "ERROR" "$tmp/lock.out" || tail -1 "$tmp/lock.out"; } | sed 's/^/    /' >&2
  exit 3
fi
if [ "$state" = locked ]; then
  echo "screens: the iPhone is locked. Unlock it, keep it unlocked, and run this again." >&2
  exit 4
fi

if [ "$build" = 1 ]; then
  echo "Building Debug for the iPhone (log: $tmp/build.log)..."
  if ! xcodebuild -project "$ROOT/EnglishPartner.xcodeproj" -scheme EnglishPartner -configuration Debug \
      -destination "id=$DEVICE" -derivedDataPath "$ROOT/build" -allowProvisioningUpdates build >"$tmp/build.log" 2>&1; then
    grep -E "error:|BUILD FAILED" "$tmp/build.log" | head -10 >&2
    echo "screens: the Debug build failed" >&2
    exit 2
  fi
  if ! $DEVICECTL device install app --device "$DEVICE" --timeout 120 \
      "$ROOT/build/Build/Products/Debug-iphoneos/EnglishPartner.app" >"$tmp/install.out" 2>&1; then
    tail -3 "$tmp/install.out" >&2
    echo "screens: couldn't install the Debug build (is the phone still unlocked?)" >&2
    exit 2
  fi
fi

mkdir -p "$OUT" || exit 2
failed=0
for name in "${names[@]}"; do
  if ! $DEVICECTL device process launch --terminate-existing --device "$DEVICE" --timeout 30 "$BUNDLE" \
      -saybolFixture "$name" >"$tmp/launch.out" 2>&1; then
    echo "$name: didn't launch: $(tail -1 "$tmp/launch.out")" >&2
    failed=1
    if grep -qi "lock" "$tmp/launch.out"; then
      echo "screens: the iPhone is locked. Unlock it and run this again." >&2
      exit 4
    fi
    continue
  fi
  sleep "$WAIT"  # the avatar loads, stands still and stops drawing 2.5 s after she is on screen
  if $DEVICECTL device capture screenshot --device "$DEVICE" --destination "$OUT/$name.png" --timeout 30 \
      >"$tmp/shot.out" 2>&1 && [ -s "$OUT/$name.png" ]; then
    echo "$name: $OUT/$name.png"
  else
    echo "$name: no screenshot: $(tail -1 "$tmp/shot.out")" >&2
    failed=1
  fi
done
[ "$failed" = 0 ] && echo "Saved ${#names[@]} screens in $OUT (not committed: the owner approves references)."
exit $failed
