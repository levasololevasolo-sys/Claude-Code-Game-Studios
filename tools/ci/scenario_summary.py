#!/usr/bin/env python3
"""Summary of the sharded scenario checks (ТЗ-DO-03 rule 4-5).

  scenario_summary.py <checks-dir> [--times-out check_times.json]

Reads <checks-dir>/<name>/result.txt (`STATUS exit seconds`, written by
run_checks.sh) and the first FAIL line of the logs. Prints a Markdown table
`check | result | seconds | first FAIL line` (for $GITHUB_STEP_SUMMARY) and
writes {name: seconds} to --times-out. Exit 0 always: the verdict is the shard
jobs' own colour."""
import argparse
import json
import re
from pathlib import Path


def first_fail(d: Path) -> str:
    for f in sorted(d.glob("*-log.txt")):
        for line in f.read_text(encoding="utf-8", errors="replace").splitlines():
            if "FAIL" in line and not re.match(r"^\s*\d+ FAILS?\s*$", line):
                return line.strip()
    return ""


def rows(root: Path) -> list:
    out = []
    for res in sorted(root.glob("**/result.txt")):
        parts = res.read_text(encoding="utf-8").split()
        if len(parts) < 3:
            continue
        out.append((res.parent.name, parts[0], int(parts[2]), first_fail(res.parent)))
    return sorted(set(out))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("root")
    ap.add_argument("--times-out")
    a = ap.parse_args()
    data = rows(Path(a.root))
    print("| check | result | seconds | first FAIL line |")
    print("|---|---|---|---|")
    for name, status, secs, fail in data:
        print("| %s | %s | %d | %s |" % (name, status, secs, fail.replace("|", "\\|")))
    counts = {}
    for _, status, _, _ in data:
        counts[status] = counts.get(status, 0) + 1
    print("\n%d checks: %s" % (len(data), ", ".join("%d %s" % (v, k) for k, v in sorted(counts.items()))))
    if a.times_out:
        Path(a.times_out).write_text(json.dumps({n: s for n, _, s, _ in data}, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
