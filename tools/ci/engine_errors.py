#!/usr/bin/env python3
"""Engine `ERROR:` gate of tools/ci/run_checks.sh (ТЗ-GG-01 rule 7).

Usage: engine_errors.py <stdout.txt> [allow.txt]
Prints every `ERROR:` block (the line and the lines of its backtrace) that
points into res://src/ and is not matched by a regex of the allow file. Exit 1
when there is one, 0 otherwise. Warnings and errors without a res://src/
backtrace are not counted."""
import re
import sys


def load_allow(path: str) -> list:
    out = []
    try:
        for line in open(path, encoding="utf-8"):
            line = line.strip()
            if line and not line.startswith("#"):
                out.append(re.compile(line))
    except OSError:
        pass
    return out


def blocks(lines: list) -> list:
    """Each `ERROR:` line with the indented/backtrace lines that follow it."""
    res = []
    i = 0
    while i < len(lines):
        if lines[i].startswith("ERROR:"):
            blk = [lines[i]]
            j = i + 1
            while j < len(lines) and (lines[j].startswith((" ", "\t")) or lines[j].startswith("GDScript backtrace")):
                blk.append(lines[j])
                j += 1
            res.append(blk)
            i = j
        else:
            i += 1
    return res


def offending(lines: list, allow: list) -> list:
    bad = []
    for blk in blocks(lines):
        text = "\n".join(blk)
        if "res://src/" not in text:
            continue
        if any(r.search(text) for r in allow):
            continue
        bad.append(blk)
    return bad


def main(argv: list) -> int:
    lines = open(argv[1], encoding="utf-8", errors="replace").read().splitlines()
    allow = load_allow(argv[2]) if len(argv) > 2 else []
    bad = offending(lines, allow)
    for blk in bad:
        print("\n".join(blk[:4]))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
