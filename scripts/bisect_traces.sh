#!/bin/sh
# Finds the commit that broke a turn-taking case, without the phone (known_good_references_for_agents.md R5): runs
# `git bisect run scripts/check_traces.sh [dir ...]` between the latest good-* tag (by its date) on HEAD's history (scripts/tag_good.sh)
# and HEAD, then resets the bisect. dirs: trace folders with an expected.json (a captured bad call's), else tests/traces.
#   scripts/bisect_traces.sh [--good TAG] [dir ...]
# A commit whose check can't judge it (bad input 2, STALE 3, SKIP 77, or no check_traces.sh yet) is skipped, never
# counted as bad. Needs a clean working tree (bisect checks out each commit).
# Exit: 0 bisect finished (the first bad commit is printed, or HEAD passes), 1 failed, 2 no good tag or bad arguments.
set -e
cd "$(dirname "$0")/.."
good=""
while [ $# -gt 0 ]; do
  case $1 in
    --good) good=${2:?--good needs a tag}; shift ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    --) shift; break ;;
    -*) echo "bisect_traces: unknown option $1" >&2; exit 2 ;;
    *) break ;;
  esac
  shift
done
if [ -z "$good" ]; then
  for t in $(git tag --list 'good-*' --merged HEAD --sort=-refname); do good=$t; break; done
fi
[ -n "$good" ] || { echo "bisect_traces: no good-* tag on HEAD's history; mark a phone-tested build with scripts/tag_good.sh" >&2; exit 2; }
git rev-parse --verify --quiet "refs/tags/$good" >/dev/null || { echo "bisect_traces: no tag $good" >&2; exit 2; }
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "bisect_traces: commit or stash your changes first (bisect checks out each commit)" >&2
  exit 1
fi
if [ "$(git rev-parse "$good^{commit}")" = "$(git rev-parse HEAD)" ]; then
  echo "HEAD is $good itself: nothing to bisect"
  exit 0
fi
# Absolute paths: bisect changes the tree, and the folders may be outside the repo (~/saybol_eval/calls/...).
dirs=""
for d in "$@"; do
  [ -d "$d" ] || { echo "bisect_traces: no folder $d" >&2; exit 2; }
  dirs="$dirs '$(cd "$d" && pwd)'"
done
# The step lives outside the repo, so every commit runs the same one; the check_traces.sh it calls is that commit's.
step="${TMPDIR:-/tmp}/bisect_traces_step.$$"
cat >"$step" <<STEP
#!/bin/sh
[ -f scripts/check_traces.sh ] || exit 125
sh scripts/check_traces.sh $dirs
code=\$?
case \$code in
  0) exit 0 ;;
  1) exit 1 ;;
  *) echo "bisect_traces: check_traces exit \$code here (it can't judge this commit), skipped"; exit 125 ;;
esac
STEP
chmod +x "$step"
trap 'rm -f "$step"' EXIT
echo "bisect between $good ($(git log -1 --format=%h "$good")) and HEAD ($(git log -1 --format=%h HEAD))"
head=0
"$step" >/dev/null 2>&1 || head=$?
case $head in
  0) echo "HEAD passes check_traces: nothing to bisect"; exit 0 ;;
  125) echo "bisect_traces: check_traces can't judge HEAD (bad input, STALE or SKIP); fix that first" >&2; exit 1 ;;
esac
trap 'git bisect reset >/dev/null 2>&1 || true; rm -f "$step"' EXIT
git bisect start HEAD "$good" >/dev/null
git bisect run "$step"
