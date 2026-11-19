#!/bin/sh
# Marks a build the owner has tried on the phone and found good (known_good_references_for_agents.md R5): an annotated
# tag good-<date> on that commit, so scripts/bisect_traces.sh can search from it. Local only unless --push is given.
#   scripts/tag_good.sh [--yes] [--push] [--date YYYY-MM-DD] [--note TEXT] [commit]
# commit: the one the phone build came from (default HEAD; a capture's build.txt names it). It asks to confirm unless
# --yes. --date: the day it was confirmed (default today). --push: also pushes this one tag to origin.
# Exit: 0 tagged (or already tagged there), 1 refused or failed, 2 bad arguments.
set -e
cd "$(dirname "$0")/.."
yes=0 push=0 day=$(date +%Y-%m-%d) note="" rev=HEAD
while [ $# -gt 0 ]; do
  case $1 in
    --yes) yes=1 ;;
    --push) push=1 ;;
    --date) day=${2:?--date needs YYYY-MM-DD}; shift ;;
    --note) note=${2:?--note needs text}; shift ;;
    -h|--help) sed -n '2,7p' "$0"; exit 0 ;;
    -*) echo "tag_good: unknown option $1" >&2; exit 2 ;;
    *) rev=$1 ;;
  esac
  shift
done
case $day in
  [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
  *) echo "tag_good: --date must be YYYY-MM-DD, not $day" >&2; exit 2 ;;
esac
commit=$(git rev-parse --verify --quiet "$rev^{commit}") || { echo "tag_good: no commit $rev" >&2; exit 1; }
tag="good-$day"
if existing=$(git rev-parse --verify --quiet "refs/tags/$tag^{commit}"); then
  if [ "$existing" = "$commit" ]; then
    echo "$tag already marks $(git log -1 --format='%h %s' "$commit")"
    exit 0
  fi
  echo "tag_good: $tag already marks another commit ($(git log -1 --format='%h' "$existing")); not moved" >&2
  exit 1
fi
summary=$(git log -1 --format='%h %s (%ad)' --date=short "$commit")
if [ "$yes" -ne 1 ]; then
  printf 'Tag %s as known good on the phone: %s? [y/N] ' "$tag" "$summary"
  read -r answer || answer=""
  case $answer in y|Y|yes) ;; *) echo "not tagged"; exit 1 ;; esac
fi
git tag -a "$tag" -m "Known good on the phone, $day${note:+: $note}" "$commit"
echo "tagged $tag: $summary"
if [ "$push" -eq 1 ]; then
  git push origin "refs/tags/$tag"
else
  echo "not pushed (local only; --push to share it)"
fi
