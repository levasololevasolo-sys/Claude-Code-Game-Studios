#!/usr/bin/env bash
# Runs the scripted integration checks (tests/integration/**, started by
# src/world/world.gd flags) under a virtual display and exits non-zero when any
# check log has a FAIL line, stdout has "SCRIPT ERROR", the engine reports a leak
# at exit (QA-03: "ObjectDB instances ... leaked", "resources still in use"),
# or a check exits non-zero.
#
# Usage: tools/ci/run_checks.sh [check-name ...]
#   no names = every check of ALL below (one per *_check_driver.gd; the perf
#   probe has its own gate, tools/perf/perf_gate.sh). `--list` prints ALL.
#   OUT (default /tmp/navi-checks) holds the logs, one folder per check:
#   stdout.txt, *-log.txt, screenshots.
#   LEAK_GATE=0 reports leaks without failing (local triage only; CI keeps 1).
#   TIMEOUT (s, default 600) per check.
# Needs: godot (4.7) and xvfb-run on PATH. CI: .github/workflows/tests.yml job
# scenario-checks (QA-06).
set -u
cd "$(dirname "$0")/../.." || exit 2
OUT="${OUT:-/tmp/navi-checks}"
GODOT="${GODOT:-godot}"
LEAK_GATE="${LEAK_GATE:-1}"
TIMEOUT="${TIMEOUT:-600}"
# name -> world.gd flag and extra arguments (one per *_check_driver.gd; drivers
# started by another driver get the parent's flag plus their switch)
ALL=(settings menu level level2 base legacy
	boss-kikimora boss-likho boss-morena boss-navi boss-fight
	vfx feel seal bg look
	enemy finisher limb parry bestiary bestiary-navi bestiary-forest bestiary-bridge lore frost miniboss
	god gods3 outfit aim weapon flare dark-audio execution swap
	run wave2 crossroads grudge meet mbrun navi navi-late
	story navi-story finale encounter features l10n l10n-150 music navi-habits needle slot-damage late-chunks
	death-story duo light route ux weapons arena-exit cam room-frame)
if [ "${1:-}" = "--list" ]; then
	printf '%s\n' "${ALL[@]}"
	exit 0
fi
CHECKS=("$@")
[ ${#CHECKS[@]} -eq 0 ] && CHECKS=("${ALL[@]}")
LEAK_RE='ObjectDB instances (were )?leaked|resources still in use at exit'
failed=()
leaky=()
for name in "${CHECKS[@]}"; do
	dir="$OUT/$name"
	rm -rf "$dir"
	mkdir -p "$dir"
	extra=()
	script=()
	saves=("--save=user://ci_$name.json" "--fresh")
	case "$name" in
		boss-navi) flag="--boss-check=$dir"; extra=("--boss=kikimora" "--navi-stage") ;;
		boss-fight) flag="--boss-fight=$dir"; extra=("--boss=kikimora") ;;
		boss-*) flag="--boss-check=$dir"; extra=("--boss=${name#boss-}") ;;
		bestiary-navi) flag="--bestiary-check=$dir"; extra=("--navi-kinds") ;;
		bestiary-forest) flag="--bestiary-check=$dir"; extra=("--loc=2") ;;
		bestiary-bridge) flag="--bestiary-check=$dir"; extra=("--loc=45") ;;
		navi) flag="--navi-check=$dir"; extra=("--navi=12") ;;
		navi-late) flag="--navi-late-check=$dir"; extra=("--navi=20") ;;
		l10n) flag="--l10n-check=$dir"; extra=("--lang=en") ;;
		l10n-150) flag="--l10n-check=$dir"; extra=("--lang=en" "--text-scale=1.5") ;;  # UX-1: no clipped Label at 150 %
		# music and slot-damage start from the main menu: a normal launch with the
		# real slots, like menu (a --save= launch skips the menu; QA-03)
		music) flag="--out=$dir"; script=("-s" "res://tests/integration/core/music_check.gd"); saves=() ;;
		slot-damage) flag="--out=$dir"; script=("-s" "res://tests/integration/core/slot_damage_check.gd"); saves=() ;;
		ux) flag="--ux-check=$dir"; extra=("--unlock-flow") ;;
		weapons) flag="--weapons-check=$dir"; extra=("--room=1") ;;
		duo) flag="--duo-check=$dir"; extra=("--room=1") ;;
		light) flag="--light-check=$dir"; extra=("--tier=1") ;;
		navi-habits) flag="--out=$dir"; script=("res://tests/integration/enemies/navi_habits_check.tscn") ;;
		# a normal launch (no --save=) is what opens the menu; it uses the real slots
		menu) flag="--menu-check=$dir"; saves=() ;;
		*) flag="--$name-check=$dir" ;;
	esac
	# arena-exit walks every mini-boss and lair of tiers 1-5 (exits after each finisher);
	# room-frame walks every tall room of tiers 1-5 (the hero in the frame); run by
	# name until the shafts pass (sw_shaft_01: the bottom is below the frame).
	limit="$TIMEOUT"
	case "$name" in arena-exit|room-frame) [ "$limit" -lt 1800 ] && limit=1800 ;; esac
	timeout "$limit" xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path . \
		--rendering-driver opengl3 --rendering-method gl_compatibility "${script[@]}" -- \
		"$flag" "${extra[@]}" "${saves[@]}" \
		> "$dir/stdout.txt" 2>&1
	code=$?
	bad=0
	[ $code -ne 0 ] && bad=1
	grep -q "SCRIPT ERROR" "$dir/stdout.txt" && bad=1
	if ls "$dir"/*-log.txt > /dev/null 2>&1; then
		grep -v -E "^\s*[0-9]+ FAILS?\s*$" "$dir"/*-log.txt | grep -q "FAIL" && bad=1  # a "0 FAIL" summary line is not a failure
	else
		bad=1
		echo "  ($name: no *-log.txt written)"
	fi
	if grep -Eq "$LEAK_RE" "$dir/stdout.txt"; then
		leaky+=("$name")
		[ "$LEAK_GATE" = "1" ] && bad=1
	fi
	if [ $bad -eq 1 ]; then
		failed+=("$name")
		echo "RED   $name (exit $code)"
		grep -h -v -E "^\s*[0-9]+ FAILS?\s*$" "$dir"/*-log.txt 2>/dev/null | grep "FAIL" | head -5 | sed "s/^/      /"
		grep -h -A2 "SCRIPT ERROR" "$dir/stdout.txt" | head -6 | sed 's/^/      /'
		grep -h -E "$LEAK_RE" "$dir/stdout.txt" | head -3 | sed 's/^/      leak: /'
	else
		echo "GREEN $name"
	fi
done
[ ${#leaky[@]} -gt 0 ] && echo "leaks at exit: ${leaky[*]}"
if [ ${#failed[@]} -gt 0 ]; then
	echo "red: ${failed[*]}"
	exit 1
fi
echo "all green"
