#!/usr/bin/env bash
# Writes assets/data/level_preload.json (LevelPreload's manifest): one Godot
# process per location key, so each key lists what its own level and boss load.
# Run after art of a location changes; the `preload` scenario check fails when
# the manifest is stale.  GODOT=<binary> tools/perf/make_level_preload.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
for k in 1 2 3 4 5; do
	xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path . --rendering-driver opengl3 \
		--rendering-method gl_compatibility -- --preload-check=/tmp/preload-write \
		--preload-write --preload-keys=$k --fresh --save=user://preload_write.json
done
