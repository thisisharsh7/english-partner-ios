#!/bin/bash
# A stand-in for `xcrun devicectl` in scripts/check_call_summary.py and scripts/check_screens.py, so capture_call.sh
# and screens.sh run with no phone.
# FAKE_PHONE: ok (default), absent (lockState times out), locked (passcode required), launchfail (launch errors),
# notrace (the turn trace named in the console isn't in the container).
json="" dest="" src="" cmd="$1 $2 $3"
while [ $# -gt 0 ]; do
  case "$1" in
    --json-output) json="$2"; shift ;;
    --destination) dest="$2"; shift ;;
    --source) src="$2"; shift ;;
  esac
  shift
done
phone="${FAKE_PHONE:-ok}"
here="$(dirname "$0")"
case "$cmd" in
  "device info lockState")
    if [ "$phone" = absent ]; then
      echo '{"info": {"outcome": "timeout"}, "error": {"code": 2}}' >"$json"
      echo "ERROR: Command timeout of 20.0 seconds exceeded."; exit 2
    fi
    locked=false; [ "$phone" = locked ] && locked=true
    echo "{\"info\": {\"outcome\": \"success\"}, \"result\": {\"passcodeRequired\": $locked, \"unlockedSinceBoot\": true}}" >"$json" ;;
  "device info apps")
    echo '{"info": {"outcome": "success"}, "result": {"apps": [{"version": "0.1", "bundleVersion": "7"}]}}' >"$json" ;;
  "device process launch")
    if [ "$phone" = launchfail ]; then echo "ERROR: The request failed because the device is locked."; exit 1; fi
    sed -n 's/^+[0-9.]* //p' "$here/good/console.log" ;;
  "device install app") ;;
  "device capture screenshot")
    printf '\211PNG\r\n\032\n' >"$dest" ;;
  "device copy from")
    if [ "$phone" = notrace ] && [ "${src%.jsonl}" != "$src" ]; then echo "ERROR: no such file"; exit 1; fi
    cp "$here/good/$(basename "$src")" "$dest" 2>/dev/null || exit 1 ;;
  *) echo "fake devicectl: unexpected $cmd" >&2; exit 64 ;;
esac
