#!/usr/bin/env python3
"""Reads tests/integration/checks.json for tools/ci/run_checks.sh (ТЗ-TD-01).

  checks_manifest.py list            names of the default run (selftests left out)
  checks_manifest.py all             every name, selftests included
  checks_manifest.py env <name>      shell assignments for one check (eval them)
  checks_manifest.py missing         world.gd launch flags the manifest does not know
Exit 1 from `missing` when there is any difference."""
import json
import re
import shlex
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "tests/integration/checks.json"
WORLD = ROOT / "src/world/world.gd"


def load(path: Path = MANIFEST) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def names(m: dict, selftests: bool = False) -> list:
    return [n for n, e in m["checks"].items() if selftests or not e.get("selftest")]


def entry(m: dict, name: str) -> dict:
    d = m["defaults"]
    e = dict(m["checks"][name])
    for k in ("timeout_s", "renderer", "save_mode", "est_s"):
        e.setdefault(k, d[k])
    e["watchdog_s"] = max(1, int(e["timeout_s"]) - int(d["watchdog_margin_s"]))
    return e


def world_flags(text: str) -> set:
    """Flags the driver-creation loop of world.gd starts (`a.begins_with("--x=")`)."""
    start = text.index('if a.begins_with("--demo=")')
    end = text.index("## Starts the game proper")
    return set(re.findall(r'begins_with\("(--[a-z0-9-]+)="\)', text[start:end]))


def missing(m: dict, text: str) -> list:
    known = {e["flag"] for e in m["checks"].values() if e["flag"] != "--out"}
    known |= set(m.get("non_check_flags", {}))
    return sorted(world_flags(text) - known)


def main(argv: list) -> int:
    m = load()
    cmd = argv[1] if len(argv) > 1 else "list"
    if cmd == "list":
        print("\n".join(names(m)))
    elif cmd == "all":
        print("\n".join(names(m, True)))
    elif cmd == "env":
        e = entry(m, argv[2])
        out = {
            "M_FLAG": e["flag"], "M_TIMEOUT": e["timeout_s"], "M_WATCHDOG": e["watchdog_s"],
            "M_RENDERER": e["renderer"], "M_SAVE": e["save_mode"], "M_EST": e["est_s"],
            "M_NEEDS": " ".join(e.get("needs", [])), "M_SELFTEST": "1" if e.get("selftest") else "0",
        }
        arrays = {"M_ARGS": e.get("args", []), "M_SCRIPT": e.get("script", []),
                  "M_GODOT_ARGS": e.get("godot_args", []), "M_POST": e.get("post", [])}
        for k, v in out.items():
            print("%s=%s" % (k, shlex.quote(str(v))))
        for k, v in arrays.items():
            print("%s=(%s)" % (k, " ".join(shlex.quote(x) for x in v)))
    elif cmd == "missing":
        diff = missing(m, WORLD.read_text(encoding="utf-8"))
        for f in diff:
            print("not in checks.json: %s" % f)
        return 1 if diff else 0
    else:
        print("unknown command", cmd, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
