#!/usr/bin/env python3
"""Splits the scenario checks over N shards (ТЗ-DO-03).

  shard_checks.py --shards N --index K   print the names of shard K (1-based), space separated

Greedy and deterministic: checks sorted by estimate descending (equal estimates
by name), each goes to the shard with the smallest sum (equal sums: the smaller
index). A check whose estimate exceeds `shard_budget_s` gets a shard of its own
and the rest is spread over the remaining shards. The estimate is `est_s` of the
manifest, else tools/ci/check_times.json, else DEFAULT_EST_S. Order inside a
shard follows the manifest. Without the manifest the names come from
`run_checks.sh --list`."""
import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_EST_S = 120
DEFAULT_BUDGET_S = 2400


def estimates(manifest, times: dict, names: list) -> dict:
    est = {}
    checks = (manifest or {}).get("checks", {})
    for n in names:
        v = checks.get(n, {}).get("est_s")
        if v is None:
            v = times.get(n, DEFAULT_EST_S)
        est[n] = float(v)
    return est


def split(names: list, est: dict, shards: int, budget: float) -> list:
    """Returns `shards` lists of names (shard i is result[i-1])."""
    result = [[] for _ in range(shards)]
    sums = [0.0] * shards
    order = sorted(names, key=lambda n: (-est[n], n))
    big = [n for n in order if est[n] > budget]
    rest = [n for n in order if est[n] <= budget]
    pool = list(range(shards))
    if big and len(big) < shards:
        for n in big:
            i = pool.pop(0)
            result[i].append(n)
            sums[i] += est[n]
    else:
        rest = order  # no shard to spare: spread everything greedily
    for n in rest:
        i = min(pool, key=lambda j: (sums[j], j))
        result[i].append(n)
        sums[i] += est[n]
    pos = {n: k for k, n in enumerate(names)}
    return [sorted(r, key=lambda n: pos[n]) for r in result]


def load_names(manifest) -> list:
    if manifest:
        return [n for n, e in manifest["checks"].items() if not e.get("selftest")]
    out = subprocess.run([str(ROOT / "tools/ci/run_checks.sh"), "--list"], capture_output=True, text=True, check=True)
    return out.stdout.split()


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--shards", type=int, required=True)
    ap.add_argument("--index", type=int, required=True)
    ap.add_argument("--manifest", default=str(ROOT / "tests/integration/checks.json"))
    ap.add_argument("--times", default=str(ROOT / "tools/ci/check_times.json"))
    a = ap.parse_args(argv)
    if a.shards < 1 or not 1 <= a.index <= a.shards:
        print("index must be within 1..shards", file=sys.stderr)
        return 2
    mp = Path(a.manifest)
    manifest = json.loads(mp.read_text(encoding="utf-8")) if mp.exists() else None
    tp = Path(a.times)
    times = json.loads(tp.read_text(encoding="utf-8")) if tp.exists() else {}
    names = load_names(manifest)
    budget = float((manifest or {}).get("shard_budget_s", DEFAULT_BUDGET_S))
    shard = split(names, estimates(manifest, times, names), a.shards, budget)[a.index - 1]
    print(" ".join(shard))
    return 0


if __name__ == "__main__":
    sys.exit(main())
