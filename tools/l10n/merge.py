#!/usr/bin/env python3
"""Fills the en column of assets/l10n/strings.csv from translation batches.

A batch is a json object {source: english}; source is a row key (DLG_..., a
json path, gd:...) or the Russian text itself. Existing translations are
overwritten only with --force. Usage:
  python3 tools/l10n/merge.py batch1.json [batch2.json ...] [--force]
"""
import csv
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import extract  # noqa: E402


def main(argv):
    force = "--force" in argv
    files = [a for a in argv if not a.startswith("--")]
    path = os.path.join("assets", "l10n", "strings.csv")
    rows = extract.read_csv(path)
    by_key = {r["key"]: r for r in rows}
    by_ru = {r["ru"].replace("\\n", "\n"): r for r in rows}
    hit = miss = 0
    for f in files:
        with open(f, encoding="utf-8") as fh:
            batch = json.load(fh)
        for src, en in batch.items():
            r = by_key.get(src) or by_ru.get(src) or by_ru.get(src.replace("\\n", "\n"))
            if r is None:
                miss += 1
                continue
            if r["en"] and not force:
                continue
            r["en"] = en.replace("\n", "\\n")
            r["context"] = r["context"].replace("STALE ", "")
            hit += 1
    with open(path, "w", encoding="utf-8", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=extract.HEADER, quoting=csv.QUOTE_ALL, lineterminator="\n")
        w.writeheader()
        w.writerows(rows)
    done = sum(1 for r in rows if r["en"])
    print("merge: %d filled, %d unknown sources; %d/%d translated (%.1f%%)" % (hit, miss, done, len(rows), 100.0 * done / max(1, len(rows))))


if __name__ == "__main__":
    main(sys.argv[1:])
