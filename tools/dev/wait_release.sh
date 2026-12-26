#!/usr/bin/env bash
# Waits for the release of a merge to main: tools/dev/wait_release.sh <full merge sha>. Run it in the background.
# Prints the newest release and the commit it was built from. Exit code 0 only if that is the given commit.
R=repos/joshuadill89/Age-of-Champions
for _ in $(seq 110); do
  S=$(gh api "$R/commits/$1/check-runs" -q '[.check_runs[]|"\(.name): \(.status) \(.conclusion)"]|join("; ")')
  [[ $S == *"Publish release: completed"* || $S == *"completed failure"* || $S == *"completed cancelled"* ]] && break
  sleep 30
done
echo "$S"; T=$(gh api "$R/releases/latest" -q .tag_name); C=$(gh api "$R/git/ref/tags/$T" -q .object.sha)
echo "$T $C"; [ "$C" = "$1" ]
