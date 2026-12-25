#!/usr/bin/env bash
# Run the automated QA playtests.
#   tools/qa/run_qa.sh [scenarios] [out_dir] [seed]
# scenarios: comma list or "all" (default). Uses a virtual display (xvfb) when available
# so screenshots are captured; otherwise runs headless without screenshots.
# Exit code: 0 pass, 1 test failure, 2 script errors in the log.
set -uo pipefail
SCEN="${1:-all}"
OUT="$(realpath -m "${2:-qa_out}")"
SEED="${3:-12345}"
GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"
LOG="$OUT/godot.log"
# The whole suite takes 19 to 24 minutes on GitHub (160 scenarios); the limit only stops a run that hangs.
LIMIT="${QA_TIMEOUT:-2700}"

ARGS=(--path "$ROOT" --resolution 1280x720 ${QA_MAX_FPS:+--max-fps "$QA_MAX_FPS"} -- --qa="$SCEN" --qa-out="$OUT" --qa-seed="$SEED" --qa-speed="${QA_SPEED:-4}")
if command -v xvfb-run >/dev/null 2>&1 && [ -z "${QA_HEADLESS:-}" ]; then
  timeout "$LIMIT" xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --rendering-driver opengl3 "${ARGS[@]}" >"$LOG" 2>&1
else
  timeout "$LIMIT" "$GODOT" --headless "${ARGS[@]}" >"$LOG" 2>&1
fi
CODE=$?

# Script errors never stop Godot, so detect them from the log.
grep -nE "SCRIPT ERROR|Parse Error|Failed to load script|Invalid (call|access|get|set)|Attempt to call|Nil" "$LOG" \
  | grep -v "^\s*$" > "$OUT/script_errors.txt" || true
# Godot prints the GDScript location on the line after an error; keep context
grep -nA2 -E "SCRIPT ERROR|Parse Error" "$LOG" > "$OUT/script_errors_context.txt" || true

grep "^\[QA\]" "$LOG" > "$OUT/qa_steps.txt" || true
# Script errors tracked by an open issue (tools/qa/known_issues.json "script_errors") don't fail the run
python3 - "$LOG" "$ROOT/tools/qa/known_issues.json" > "$OUT/script_error_counts.txt" <<'PY'
import json,sys,re
known=json.load(open(sys.argv[2])).get("script_errors",[])
lines=[l.rstrip() for l in open(sys.argv[1],errors="replace") if re.search(r"SCRIPT ERROR|Parse Error",l)]
new=[l for l in lines if not any(k["contains"] in l for k in known)]
kn=len(lines)-len(new)
print(f"{len(new)} {kn}")
PY
NERR=$(cut -d' ' -f1 "$OUT/script_error_counts.txt")
NKNOWN=$(cut -d' ' -f2 "$OUT/script_error_counts.txt")

{
  echo "## Automated QA playtest"
  echo
  if [ -f "$OUT/qa_report.json" ]; then
    python3 - "$OUT/qa_report.json" "$ROOT/tools/qa/known_issues.json" "$OUT/verdict.txt" <<'PY'
import json,sys
r=json.load(open(sys.argv[1]))
known=json.load(open(sys.argv[2])).get("known",[])
def known_issue(scen,c):
    for k in known:
        if k.get("scenario")==scen and k.get("req")==c["req"] and k.get("msg_contains","") in c["msg"]:
            return k.get("issue","known")
    return None
new_fail=0; known_fail=0; rows=[]
for s in r['results']:
    bad=[]
    for c in s['checks']:
        if c['ok']: continue
        ki=known_issue(s['scenario'],c)
        if ki: known_fail+=1; bad.append(f"`{c['req']}` {c['msg']} (known: {ki})")
        else: new_fail+=1; bad.append(f"**`{c['req']}` {c['msg']}**" + (f"<br><sub>diag: {c['diag']}</sub>" if c.get('diag') else ""))
    icon='✅' if s['passed'] else ('🟡' if all('(known:' in b for b in bad) else '❌')
    rows.append(f"| {s['scenario']} | {icon} | {'<br>'.join(bad)} |")
viol=[v for v in r['invariant_violations'] if not any(k.get("scenario")=="*invariant*" and k.get("msg_contains","") in v['msg'] for k in known)]
ok = new_fail==0 and not viol
print(f"**Result:** {'✅ PASS' if ok else '❌ FAIL'} ({new_fail} new failures, {known_fail} known, {len(viol)} invariant violations; seed {r['seed']}, {r['duration_s']:.0f}s)\n")
print("| Scenario | Result | Failed checks |\n|---|---|---|"); print("\n".join(rows))
if r['invariant_violations']:
    print("\n**Invariant violations**")
    for v in r['invariant_violations']:
        tag=" (known)" if v not in viol else ""
        print(f"- ({v['scenario']}) {v['msg']}{tag}")
open(sys.argv[3],"w").write("pass" if ok else "fail")
PY
  else
    echo "**Result:** ❌ no report produced (Godot exit code $CODE). See godot.log."
    # Agents can't download CI artifacts, so put the end of the log (QA steps + crash backtrace) in the summary.
    echo
    echo "<details><summary>Last lines of godot.log</summary>"
    echo
    echo '```'
    grep -v "^ALSA lib" "$LOG" | tail -n 60
    echo '```'
    echo "</details>"
  fi
  echo
  echo "**Script errors in log:** $NERR new, $NKNOWN known (tracked in tools/qa/known_issues.json)"
  if [ "$NERR" -gt 0 ]; then
    echo
    echo '```'
    python3 - "$OUT/script_errors_context.txt" "$ROOT/tools/qa/known_issues.json" <<'PY'
import json,sys
known=json.load(open(sys.argv[2])).get("script_errors",[])
seen=set(); out=[]
lines=open(sys.argv[1],errors="replace").read().splitlines()
for i,l in enumerate(lines):
    if "SCRIPT ERROR" in l or "Parse Error" in l:
        if any(k["contains"] in l for k in known): continue
        key=l.split(":",1)[-1].strip()
        if key in seen: continue
        seen.add(key); out.append(l)
        if i+1 < len(lines): out.append(lines[i+1])
print("\n".join(out[:40]))
PY
    echo '```'
  fi
} > "$OUT/summary.md"
cat "$OUT/summary.md"

if [ ! -f "$OUT/qa_report.json" ]; then exit 1; fi
if [ "$NERR" -gt 0 ]; then exit 2; fi
[ "$(cat "$OUT/verdict.txt" 2>/dev/null)" = "pass" ] && exit 0 || exit 1
