#!/usr/bin/env bash
# Perf gate for CI (no GPU): runs the --perf-check probe headless and checks the
# CPU ms per frame against assets/data/budgets.json. Usage: tools/perf/perf_gate.sh
# (GODOT=godot, OUT=dir). Exit 1 when over a budget or the probe fails.
set -u
cd "$(dirname "$0")/../.." || exit 2
OUT="${OUT:-${TMPDIR:-/tmp}/navi-perf}"
GODOT="${GODOT:-godot}"
vwarn=$(tools/ci/check_godot_version.sh "$GODOT")
if [ -n "$vwarn" ]; then
	echo "$vwarn"
	{ [ "${CI:-}" = "true" ] || [ "${CI:-}" = "1" ]; } && exit 2
fi
rm -rf "$OUT"
mkdir -p "$OUT"
timeout 600 "$GODOT" --headless --path . --disable-vsync -- --perf-check="$OUT" --perf-short --fresh --save=user://perf_gate_save.json > "$OUT/stdout.txt" 2>&1
code=$?
if [ $code -ne 0 ] || grep -q "SCRIPT ERROR" "$OUT/stdout.txt"; then
	echo "perf probe failed (exit $code)"
	tail -20 "$OUT/stdout.txt"
	exit 1
fi
[ -n "$vwarn" ] && sed -i "1i $vwarn" "$OUT/perf-check-log.txt"
python3 tools/perf/check_budgets.py "$OUT/perf-check-log.txt" headless
