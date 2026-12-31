#!/usr/bin/env bash
# Plays whole games by itself, about 20 times faster than real time, to measure balance (scripts/qa/AutoPlayer.gd).
#   tools/qa/autoplay.sh <out_dir> <games> [numbers] [minutes]
# games:   "level:land:maps:army[:seconds between orders]", several separated by spaces; every game is a run of its own, 4 at once.
#          level easy, medium or hard; land goblins, zombies, minotaurs, lizardfolk or dragons; maps "3" or "1-4" (the
#          same number gives exactly the same game again); army = how many champions it waits for before it attacks;
#          seconds between orders: 3 if left out.
# numbers: JSON with other values for the level, tried without changing the game, e.g. '{"health":3.5,"base":{"health":2,"damage":1.5,"buildings":2}}'
# minutes: time limit of one game, 40 if left out.
# Example: tools/qa/autoplay.sh /tmp/ap "hard:goblins:1-4:10 hard:zombies:1-4:10"
# Four games take about half a minute. Results: <out_dir>/results.jsonl, one line per game; the summary is printed at the end.
# Compare at least 20 games of each kind: of only four, 0 or 3 can be won by chance. The player is simple, so compare
# its results with each other, not with what a person can do.
set -uo pipefail
[ $# -ge 2 ] || { sed -n 2,13p "$0"; exit 2; }
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(realpath -m "$1")"; JOBS=()
for g in $2; do  # one job for each map
  IFS=: read -r level land maps rest <<<"$g"
  for m in $(seq "${maps%-*}" "${maps#*-}"); do JOBS+=("$level:$land:$m:$rest"); done
done
[ ${#JOBS[@]} -gt 0 ] || { echo "no games in \"$2\""; exit 2; }
export ROOT OUT NUMBERS="${3:-}" MINUTES="${4:-40}" GODOT="${GODOT:-godot}"
mkdir -p "$OUT"
run() {  # each run needs its own user folder
  local d="$OUT/$(tr ':' '_' <<<"$1")"; mkdir -p "$d"
  XDG_DATA_HOME="$d/user" timeout "${QA_TIMEOUT:-2700}" "$GODOT" --headless --fixed-fps 60 --path "$ROOT" -- --qa=autoplay --qa-out="$d" --qa-seed=1 \
    --qa-game="$1" --qa-numbers="$NUMBERS" --qa-minutes="$MINUTES" >"$d/godot.log" 2>&1
  rm -rf "$d/user"
  grep -q "^\[QA\] RESULT" "$d/godot.log" || { echo "$1 did not finish, see $d/godot.log"; return 1; }
  ! grep -m1 -A2 "SCRIPT ERROR\|✗" "$d/godot.log"
}
export -f run
printf '%s\n' "${JOBS[@]}" | xargs -P 4 -I{} bash -c 'run "$1"' _ {}; RC=$?
for j in "${JOBS[@]}"; do sed -n 's/^\[QA\] AUTOPLAY //p' "$OUT/${j//:/_}/godot.log"; done > "$OUT/results.jsonl"
python3 - "$OUT/results.jsonl" <<'PY'
import collections, json, statistics, sys
games = collections.defaultdict(list)
for line in open(sys.argv[1]):
    g = json.loads(line)
    games[g["level"], g["land"], int(g["army"])].append(g)
clock = lambda s: "%d:%02d" % divmod(int(s), 60)
def row(name, gs):
    won = [g["time"] for g in gs if g["won"]]
    print("%-28s won %d of %d, lost %d, %s, %.1f champions lost per game, %.1f raids" % (name, len(won), len(gs), sum(g["lost"] for g in gs),
        "won after %s (%s to %s)" % tuple(clock(f(won)) for f in (statistics.median, min, max)) if won else "never won",
        statistics.mean(g["trained"] - g["alive"] for g in gs), statistics.mean(g["raids"] for g in gs)))
for k in sorted(games):
    row("%s, %s, army %d" % k, games[k])
if len(games) > 1:
    row("all", [g for gs in games.values() for g in gs])
PY
exit $RC
