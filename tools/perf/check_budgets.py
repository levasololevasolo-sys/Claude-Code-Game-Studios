"""Perf gate: compares the 'everything on' line and the 'system <name> <ms>'
lines of a perf-check-log.txt with assets/data/budgets.json (scenes, systems_ms).
Prints observations and exits 1 on a violation.

    python3 tools/perf/check_budgets.py <perf-check-log.txt> [headless|gpu]
"""
import json
import os
import re
import sys

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))


def parse(line):
    """{'frame', 'p95', 'process', 'physics', 'calls', 'nodes'} from one log line, or None."""
    m = re.search(r'frame\s+([\d.]+) ms \(p50 [\d.]+, p95 ([\d.]+).*?\| process\s+([\d.]+) ms \| physics\s+([\d.]+) ms \| draw calls\s+(\d+) \| nodes (\d+)', line)
    if not m:
        return None
    return dict(zip(('frame', 'p95', 'process', 'physics', 'calls', 'nodes'), map(float, m.groups())))


def parse_system(line):
    """(name, ms) from a 'system <name> <ms>' line, or None."""
    m = re.match(r'system\s+(\S+)\s+(-?[\d.]+)', line.strip())
    return (m.group(1), float(m.group(2))) if m else None


def check(line, budget, mode):
    """List of violation strings for one log line against the scene budget."""
    v = parse(line)
    if v is None:
        return ['unparsable line: ' + line.strip()]
    lim = budget[mode]
    if mode == 'headless':
        pairs = (('frame_ms', 'frame'), ('p95_ms', 'p95'))
    else:
        pairs = (('p95_ms', 'p95'), ('draw_calls', 'calls'), ('nodes', 'nodes'))
    out = []
    for key, name in pairs:
        if v[name] > lim[key]:
            out.append('%s %.1f over budget %s' % (name, v[name], lim[key]))
    return out


def check_systems(measured, limits):
    """(violations, notes) of the measured {name: ms} against systems_ms."""
    bad, notes = [], []
    for name, lim in sorted(limits.items()):
        if name.startswith('_'):
            continue
        if name not in measured:
            notes.append('system %s not measured in this log (budget %s ms)' % (name, lim))
        elif measured[name] > float(lim):
            bad.append('system %s %.2f ms over budget %s' % (name, measured[name], lim))
        else:
            notes.append('system %s %.2f ms within %s' % (name, measured[name], lim))
    return bad, notes


def main():
    log = sys.argv[1]
    mode = sys.argv[2] if len(sys.argv) > 2 else 'headless'
    budgets = json.load(open(os.path.join(REPO, 'assets', 'data', 'budgets.json'), encoding='utf-8'))
    bad = 0
    seen = False
    measured = {}
    for line in open(log, encoding='utf-8'):
        sysv = parse_system(line)
        if sysv:
            measured[sysv[0]] = sysv[1]
            continue
        for scene, b in budgets['scenes'].items():
            if line.startswith(scene):
                seen = True
                errs = check(line, b, mode)
                print(('FAIL ' if errs else 'ok   ') + line.strip()[:110])
                for e in errs:
                    print('     ' + e)
                bad += len(errs)
    if not seen:
        print('FAIL no budgeted scene line in', log)
        bad += 1
    errs, notes = check_systems(measured, budgets.get('systems_ms', {}))
    for n in notes:
        print('ok   ' + n if 'within' in n else 'note ' + n)
    for e in errs:
        print('FAIL ' + e)
    bad += len(errs)
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
