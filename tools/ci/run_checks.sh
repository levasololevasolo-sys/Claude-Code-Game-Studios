#!/usr/bin/env bash
# Runs the scripted integration checks (tests/integration/**, started by
# src/world/world.gd flags) under a virtual display. The list, the arguments,
# the timeouts and the renderer of every check come from
# tests/integration/checks.json (TD-01); there is no list in this script.
#
# Usage: tools/ci/run_checks.sh [options] [check-name ...]
#   no names          = every check of the manifest (selftests left out)
#   --list            print the names of the default run
#   --list-missing    world.gd launch flags the manifest does not know (exit 1)
#   --names-required  exit 0 with "empty" when no name is given (CI shards)
#   --check-selftest-error  run the harness self-test: a script error on purpose
#                     must come back RED, exit 3, in < 15 s
# Result line per check: GREEN|RED|HANG|ENV <name> (exit N, t s)
#   RED  = FAIL line in a log, SCRIPT ERROR, engine ERROR from res://src/,
#          a leak at exit, or exit 3 (script error caught by the watchdog)
#   HANG = exit 4 (watchdog timer) or 124 (outer timeout: the engine hung)
#   ENV  = a failing check marked needs:[audio] on the dummy audio driver; it is
#          printed but does not colour the run
# Environment: OUT (default /tmp/navi-checks) holds one folder per check.
#   LEAK_GATE=0 reports leaks without failing; ENGINE_ERROR_GATE=0 likewise for
#   `ERROR:` lines (local triage only). LEAK_DIAG=1 launches a leaking check
#   once more with --verbose and writes the leaked objects to leak-why.txt. TIMEOUT (s) overrides every timeout_s.
#   Slots checks (menu, music, slot-damage) delete save slots: refused without
#   CI=1 or NAVI_CHECKS_ALLOW_SLOTS=1 (their user dir is sandboxed under OUT).
# The editor version is checked against tools/ci/toolchain.env (WARN, exit 2 in CI).
# Needs: godot (4.7), xvfb-run, python3 on PATH. CI: .github/workflows/tests.yml.
set -u
cd "$(dirname "$0")/../.." || exit 2
OUT="${OUT:-/tmp/navi-checks}"
GODOT="${GODOT:-godot}"
LEAK_GATE="${LEAK_GATE:-1}"
LEAK_DIAG="${LEAK_DIAG:-0}"
ENGINE_ERROR_GATE="${ENGINE_ERROR_GATE:-1}"
MAN="python3 tools/ci/checks_manifest.py"
names_required=0
selftest=0
CHECKS=()
while [ $# -gt 0 ]; do
	case "$1" in
		--list) $MAN list; exit $? ;;
		--list-missing) $MAN missing; exit $? ;;
		--names-required) names_required=1 ;;
		--check-selftest-error) selftest=1; CHECKS+=("selftest-error") ;;
		-*) echo "unknown option $1" >&2; exit 2 ;;
		*) CHECKS+=("$1") ;;
	esac
	shift
done
if [ ${#CHECKS[@]} -eq 0 ]; then
	if [ $names_required -eq 1 ]; then
		echo "empty: no checks for this shard"
		exit 0
	fi
	mapfile -t CHECKS < <($MAN list)
fi
# DO-02: the editor must be the pinned one; a mismatch is a warning on a dev
# machine (also the first line of every *-log.txt) and exit 2 in CI
vwarn=$(tools/ci/check_godot_version.sh "$GODOT")
if [ -n "$vwarn" ]; then
	echo "$vwarn"
	if [ "${CI:-}" = "true" ] || [ "${CI:-}" = "1" ]; then
		exit 2
	fi
fi
LEAK_RE='ObjectDB instances (were )?leaked|resources still in use at exit'
DUMMY_RE='falling back to the dummy driver'
failed=()
hung=()
envs=()
leaky=()
for name in "${CHECKS[@]}"; do
	if ! envs_out=$($MAN env "$name" 2>/dev/null); then
		echo "RED   $name (not in tests/integration/checks.json)"
		failed+=("$name")
		continue
	fi
	eval "$envs_out"
	dir="$OUT/$name"
	if [ "$M_SAVE" = "slots" ] && [ "${CI:-}" != "1" ] && [ "${CI:-}" != "true" ] && [ "${NAVI_CHECKS_ALLOW_SLOTS:-}" != "1" ]; then
		echo "RED   $name (refused: slots check deletes save slots; set CI=1 or NAVI_CHECKS_ALLOW_SLOTS=1)"
		failed+=("$name")
		continue
	fi
	rm -rf "$dir"
	mkdir -p "$dir"
	timeout_s="${TIMEOUT:-$M_TIMEOUT}"
	wd=$((timeout_s - 10))
	[ $wd -lt 1 ] && wd=1
	saves=()
	[ "$M_SAVE" = "arg" ] && saves=("--save=user://ci_$name.json" "--fresh")
	watch=()
	# a SceneTree script (-s) never loads world.gd, so it has no watchdog hook
	if [ ${#M_SCRIPT[@]} -eq 0 ] || [ "${M_SCRIPT[0]}" != "-s" ]; then
		watch=("--watchdog=$wd" "--watchdog-dir=$dir")
	fi
	if [ "$M_FLAG" = "--out" ]; then
		flagarg="--out=$dir"
	else
		flagarg="$M_FLAG=$dir"
	fi
	runenv=()
	[ "$M_SAVE" = "slots" ] && runenv=("XDG_DATA_HOME=$dir/xdg")
	# run_one <stdout file> [extra engine args]: one launch of the check
	run_one() {
		local outf="$1"; shift
		if [ "$M_RENDERER" = "headless" ]; then
			env "${runenv[@]}" timeout "$timeout_s" "$GODOT" --headless --path . "$@" "${M_GODOT_ARGS[@]}" "${M_SCRIPT[@]}" -- \
				"$flagarg" "${M_ARGS[@]}" "${saves[@]}" "${watch[@]}" > "$outf" 2>&1
		else
			env "${runenv[@]}" timeout "$timeout_s" xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path . \
				--rendering-driver opengl3 --rendering-method gl_compatibility "$@" "${M_GODOT_ARGS[@]}" "${M_SCRIPT[@]}" -- \
				"$flagarg" "${M_ARGS[@]}" "${saves[@]}" "${watch[@]}" > "$outf" 2>&1
		fi
	}
	start=$SECONDS
	run_one "$dir/stdout.txt"
	code=$?
	secs=$((SECONDS - start))
	bad=0
	hang=0
	[ $code -ne 0 ] && bad=1
	{ [ $code -eq 124 ] || [ $code -eq 4 ]; } && hang=1
	# a parse/compile error leaves the engine idle until the outer timeout: that is a defect (RED), not a hang
	if grep -q "SCRIPT ERROR" "$dir/stdout.txt"; then
		bad=1
		[ $code -eq 124 ] && hang=0
	fi
	if ls "$dir"/*-log.txt > /dev/null 2>&1; then
		grep -v -E "^\s*[0-9]+ FAILS?\s*$" "$dir"/*-log.txt | grep -q "FAIL" && bad=1  # a "0 FAIL" summary line is not a failure
	else
		bad=1
		echo "  ($name: no *-log.txt written)"
	fi
	if [ ${#M_POST[@]} -gt 0 ] && [ $bad -eq 0 ]; then
		post=("${M_POST[@]//\{dir\}/$dir}")
		"${post[@]}" > "$dir/post.txt" 2>&1 || { bad=1; echo "  ($name: ${post[0]} ${post[1]} failed)"; sed 's/^/      /' "$dir/post.txt" | head -8; }
	fi
	if [ -n "$vwarn" ]; then
		for lg in "$dir"/*-log.txt; do [ -f "$lg" ] && sed -i "1i $vwarn" "$lg"; done
	fi
	if grep -Eq "$LEAK_RE" "$dir/stdout.txt"; then
		leaky+=("$name")
		[ "$LEAK_GATE" = "1" ] && bad=1
		# LEAK_DIAG=1: launch the check once more with --verbose, which names
		# the leaked objects (an observation for the log; the result stands)
		if [ "$LEAK_DIAG" = "1" ]; then
			run_one "$dir/stdout-verbose.txt" --verbose
			grep -h -E "Leaked instance|Orphan StringName|Resource still in use|resources still in use" "$dir/stdout-verbose.txt" \
				| sort | uniq -c | sort -rn | head -12 > "$dir/leak-why.txt"
			[ -s "$dir/leak-why.txt" ] || echo "(the --verbose launch did not leak)" > "$dir/leak-why.txt"
		fi
	fi
	eng=$(python3 tools/ci/engine_errors.py "$dir/stdout.txt" tools/ci/allowed_engine_errors.txt)
	if [ -n "$eng" ] && [ "$ENGINE_ERROR_GATE" = "1" ]; then
		bad=1
	fi
	if [ $hang -eq 1 ]; then
		status=HANG
		hung+=("$name")
	elif [ $bad -eq 1 ]; then
		status=RED
		if [[ " $M_NEEDS " == *" audio "* ]] && grep -q "$DUMMY_RE" "$dir/stdout.txt"; then
			status=ENV
			envs+=("$name")
		else
			failed+=("$name")
		fi
	else
		status=GREEN
	fi
	printf '%-5s %s (exit %s, %s s)\n' "$status" "$name" "$code" "$secs"
	printf '%s %s %s\n' "$status" "$code" "$secs" > "$dir/result.txt"  # read by scenario_summary.py
	if [ "$status" != "GREEN" ]; then
		grep -h -v -E "^\s*[0-9]+ FAILS?\s*$" "$dir"/*-log.txt 2>/dev/null | grep "FAIL" | head -5 | sed "s/^/      /"
		grep -h -A2 "SCRIPT ERROR" "$dir/stdout.txt" | head -6 | sed 's/^/      /'
		grep -h -E "$LEAK_RE" "$dir/stdout.txt" | head -3 | sed 's/^/      leak: /'
		# what the check quit in, and the last lines before the leak report
		if grep -Eq "$LEAK_RE" "$dir/stdout.txt"; then
			grep -h "^\[check-exit\]" "$dir/stdout.txt" | head -1 | cut -c1-400 | sed 's/^/      leak-exit: /'
			grep -h -B6 -m1 -E "$LEAK_RE" "$dir/stdout.txt" | head -6 | cut -c1-200 | sed 's/^/      leak-tail: /'
		fi
		[ -f "$dir/leak-why.txt" ] && sed 's/^/      leak-why: /' "$dir/leak-why.txt"
		[ -n "$eng" ] && [ "$ENGINE_ERROR_GATE" = "1" ] && echo "$eng" | head -6 | sed 's/^/      engine: /'
	fi
	if [ $selftest -eq 1 ] && [ "$name" = "selftest-error" ]; then
		if [ "$status" = "RED" ] && [ $code -eq 3 ] && [ $secs -lt 15 ]; then
			echo "SELFTEST OK: a script error is RED, exit 3, in $secs s"
			exit 0
		fi
		echo "SELFTEST FAILED: expected RED exit 3 in < 15 s, got $status exit $code in $secs s"
		exit 1
	fi
done
[ ${#leaky[@]} -gt 0 ] && echo "leaks at exit: ${leaky[*]}"
[ ${#envs[@]} -gt 0 ] && echo "env (not counted): ${envs[*]}"
[ ${#hung[@]} -gt 0 ] && echo "hung: ${hung[*]}"
if [ ${#failed[@]} -gt 0 ] || [ ${#hung[@]} -gt 0 ]; then
	[ ${#failed[@]} -gt 0 ] && echo "red: ${failed[*]}"
	exit 1
fi
echo "all green"
