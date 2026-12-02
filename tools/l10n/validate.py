#!/usr/bin/env python3
"""Localization validator (redesign-plan Т-12), the CI twin of src/core/loc_check.gd.

Reports for assets/l10n/strings.csv: rows without English (per source file),
placeholder mismatches (%d, %s, %.1f, {name} must match the Russian in order),
STALE rows (Russian changed after translating), dialogue / scene text keys that
have no row, and the coverage. Exit code 1 on placeholder mismatches or
unknown keys; with --strict also on any missing translation.
Usage: python3 tools/l10n/validate.py [--strict] [--list]
"""
import collections
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import extract  # noqa: E402

SPEC = re.compile(r"%[+\-0-9.]*[dsf]|\{[a-z_0-9]+\}")


def text_keys(root):
    """Every "text" key of a dialogue-style row in the data json."""
    out = []
    ddir = os.path.join(root, "assets", "data")
    for f in ("dialogue.json", "scenes.json"):
        p = os.path.join(ddir, f)
        if not os.path.exists(p):
            continue
        found = []
        with open(p, encoding="utf-8") as fh:
            extract.walk_json(f, json.load(fh), "", found)
        out += [(k, ru) for k, ru, _c in found if ":" not in k]
    return out


def main(argv):
    rows = extract.read_csv(os.path.join("assets", "l10n", "strings.csv"))
    have = {r["key"] for r in rows}
    have_ru = {r["ru"] for r in rows}
    miss = [r for r in rows if not r["en"]]
    bad = [r["key"] for r in rows if r["en"] and SPEC.findall(r["ru"]) != SPEC.findall(r["en"])]
    stale = [r["key"] for r in rows if r["context"].startswith("STALE")]
    unknown = [k for k, ru in text_keys(".") if k not in have and ru not in have_ru]
    by_src = collections.Counter(r["context"].replace("STALE ", "").split(":")[0] for r in miss)
    done = len(rows) - len(miss)
    print("validate: %d rows, %d translated (%.1f%%)" % (len(rows), done, 100.0 * done / max(1, len(rows))))
    for src, n in by_src.most_common():
        print("  missing en: %4d  %s" % (n, src))
    for k in bad:
        print("  placeholder mismatch: %s" % k)
    for k in stale:
        print("  stale: %s" % k)
    for k in unknown:
        print("  unknown text key (run extract.py): %s" % k)
    if "--list" in argv:
        for r in miss:
            print("  todo: %s\t%s" % (r["key"], r["ru"][:80]))
    return 1 if (bad or unknown or ("--strict" in argv and miss)) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
