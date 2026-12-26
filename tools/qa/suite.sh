#!/usr/bin/env bash
# The whole automated playtest in 3 parallel parts: 10 to 14 minutes instead of 25 on a 4-core machine.
#   tools/qa/suite.sh <out_dir> [seed] [scenarios]      scenarios: comma list, default: all default scenarios
# Reports: <out_dir>/part0..2/summary.md. Exit code 0 only if every part passes.
set -uo pipefail
cd "$(dirname "$0")/../.."
[ $# -ge 1 ] || { sed -n 2,4p tools/qa/suite.sh; exit 2; }
OUT="$(realpath -m "$1")"; SEED="${2:-12345}"
LIST="${3:-$(grep -oP '^const DEFAULT_SCENARIOS := \[\K[^\]]*' scripts/qa/QARunner.gd | tr -d '" ')}"
mapfile -t ALL < <(tr , '\n' <<<"$LIST" | grep .)
[ ${#ALL[@]} -gt 0 ] || { echo "no scenarios found"; exit 2; }
mkdir -p "$OUT/shaders"
export MESA_SHADER_CACHE_DIR="${MESA_SHADER_CACHE_DIR:-$OUT/shaders}"
part() {  # each part needs its own user folder, or the parts overwrite each other's saves
  local s=() i; for i in "${!ALL[@]}"; do [ $((i % 3)) = "$1" ] && s+=("${ALL[$i]}"); done
  [ ${#s[@]} -gt 0 ] || return 0
  XDG_DATA_HOME="$OUT/user$1" tools/qa/run_qa.sh "$(IFS=,; echo "${s[*]}")" "$OUT/part$1" "$SEED" >/dev/null 2>&1
}
PIDS=(); for k in 0 1 2; do part $k & PIDS+=($!); done
RC=0; for p in "${PIDS[@]}"; do wait "$p" || RC=1; done
echo "${#ALL[@]} scenarios, seed $SEED"
for k in 0 1 2; do [ -f "$OUT/part$k/summary.md" ] && grep -E "Result:|❌ \||Script errors" "$OUT/part$k/summary.md" | cut -c1-420; done
exit $RC
