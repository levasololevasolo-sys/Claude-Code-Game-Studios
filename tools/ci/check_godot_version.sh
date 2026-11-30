#!/usr/bin/env bash
# Compares `$GODOT --version` with GODOT_VERSION of tools/ci/toolchain.env
# (ТЗ-DO-02 rule 3). Prints nothing when they agree, else
# `WARN godot <actual> != toolchain <expected>` and exits 1.
#   tools/ci/check_godot_version.sh [godot-binary]
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
source "${TOOLCHAIN_ENV:-$here/toolchain.env}"
bin="${1:-${GODOT:-godot}}"
full="$("$bin" --version 2>/dev/null | head -1)"
have="$(echo "$full" | sed -E 's/^([0-9]+\.[0-9]+(\.[0-9]+)?)\..*/\1/')"
if [ "$have" != "$GODOT_VERSION" ]; then
	echo "WARN godot ${full:-<not found>} != toolchain $GODOT_VERSION"
	exit 1
fi
