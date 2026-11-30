#!/usr/bin/env bash
# Runs the scripted integration checks (tests/integration/**, started by
# src/world/world.gd flags) under a virtual display and exits non-zero when any
# check log has a FAIL line, stdout has "SCRIPT ERROR", or a check exits non-zero.
#
# Usage: tools/ci/run_checks.sh [check-name ...]
#   names: settings level base boss-kikimora boss-likho boss-morena vfx seal needle late-chunks arena-exit
#   no names = all of them. OUT (default /tmp/navi-checks) holds the logs.
# Needs: godot (4.7) and xvfb-run on PATH. Not wired into CI workflows.
set -u
cd "$(dirname "$0")/../.." || exit 2
OUT="${OUT:-/tmp/navi-checks}"
GODOT="${GODOT:-godot}"
ALL=(settings level base boss-kikimora boss-likho boss-morena vfx seal needle late-chunks arena-exit)
CHECKS=("$@")
[ ${#CHECKS[@]} -eq 0 ] && CHECKS=("${ALL[@]}")
failed=()
for name in "${CHECKS[@]}"; do
	dir="$OUT/$name"
	rm -rf "$dir"
	mkdir -p "$dir"
	extra=()
	case "$name" in
		boss-*) flag="--boss-check=$dir"; extra=("--boss=${name#boss-}") ;;
		*) flag="--$name-check=$dir" ;;
	esac
	# arena-exit walks every mini-boss and lair of tiers 1-4 (exits after each finisher).
	limit=600
	[ "$name" = "arena-exit" ] && limit=1800
	timeout "$limit" xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path . \
		--rendering-driver opengl3 --rendering-method gl_compatibility -- \
		"$flag" "${extra[@]}" --save="user://ci_$name.json" --fresh \
		> "$dir/stdout.txt" 2>&1
	code=$?
	bad=0
	[ $code -ne 0 ] && bad=1
	grep -q "SCRIPT ERROR" "$dir/stdout.txt" && bad=1
	if ls "$dir"/*-log.txt > /dev/null 2>&1; then
		grep -q "FAIL" "$dir"/*-log.txt && bad=1
	else
		bad=1
		echo "  ($name: no *-log.txt written)"
	fi
	if [ $bad -eq 1 ]; then
		failed+=("$name")
		echo "RED   $name (exit $code)"
		grep -h "FAIL" "$dir"/*-log.txt 2>/dev/null | head -5 | sed 's/^/      /'
		grep -h -A2 "SCRIPT ERROR" "$dir/stdout.txt" | head -6 | sed 's/^/      /'
	else
		echo "GREEN $name"
	fi
done
if [ ${#failed[@]} -gt 0 ]; then
	echo "red: ${failed[*]}"
	exit 1
fi
echo "all green"
