#!/usr/bin/env bash
# Waits for the checks of a commit (about 20 minutes): tools/dev/wait_ci.sh <full head sha>. Run it in the background.
R=repos/joshuadill89/Age-of-Champions
for _ in $(seq 100); do
  S=$(gh api "$R/commits/$1/check-runs" -q '.check_runs[]|"\(.name) \(.status) \(.conclusion)"')
  grep -q "failure\|cancelled" <<<"$S" && break
  grep -q "^QA playtest completed" <<<"$S" && grep -q "^Build APK completed" <<<"$S" && break
  sleep 30
done
echo "$S"; [ "$(grep -cE '^(QA playtest|Build APK) completed success' <<<"$S")" = 2 ]
