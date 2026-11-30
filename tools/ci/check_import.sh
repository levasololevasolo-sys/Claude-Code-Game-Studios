#!/usr/bin/env bash
# Imports the project and fails on any `ERROR:` outside tools/ci/import_allow.txt
# (ТЗ-DO-02 rule 4). The import itself is no longer `|| true`.
#   tools/ci/check_import.sh [log-file]   (default import.log)
set -u
cd "$(dirname "$0")/../.." || exit 2
log="${1:-import.log}"
godot --headless --path . --import > "$log" 2>&1
code=$?
bad=$(grep -a "ERROR:" "$log" | python3 -c '
import re, sys
allow = [re.compile(l.strip()) for l in open("tools/ci/import_allow.txt", encoding="utf-8") if l.strip() and not l.startswith("#")]
for line in sys.stdin:
    if not any(r.search(line) for r in allow):
        print(line, end="")
')
if [ -n "$bad" ]; then
	echo "import errors outside tools/ci/import_allow.txt:"
	echo "$bad" | head -20
	exit 1
fi
if [ $code -ne 0 ]; then
	echo "godot --import exited $code"
	tail -20 "$log"
	exit 1
fi
echo "import ok"
