"""QA backtracking of graph levels (owner's note 2026-11-30: "все комнаты должны
быть проходимы, чтобы я мог спокойно возвращаться назад"). For each dumped level
(tests/integration/qa/level_dump.tscn) the hero's jump physics (reach_sim) gives
the standing nodes reachable from the start P; every one of them must lead back
to P. A node that cannot is a one-way drop; nodes are grouped by room and
template. Trail gates are not modelled (the grid has no roots), so a way back
through another trail also counts; the tool reports, it does not judge.
Usage: python3 backtrack.py <levels dir> <reach_sim binary> [--no-dj] [--max N]
Exit 1 when any level has a one-way room."""
import sys, os, glob, json, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import reach
import traps


def check(path, binp, dj=True):
    L = json.load(open(path))
    nodes, adj = reach.graph(L, binp, dj)
    P = [m for m in L['marks'] if m['ch'] == 'P'][0]
    st = reach.node_for(nodes, P['c'])
    if not st:
        return {'no start': 1}, L
    fwd = reach.bfs(adj, st[0])
    back = traps.rev_bfs(adj, [st[0]])
    stuck = fwd - back
    rooms = collections.Counter()
    for n in stuck:
        ri = traps.room_of(L, n)
        if ri >= 0:
            r = L['rooms'][ri]
            rooms[(ri, r['kind'], r['id'].split('~')[0])] += 1
    return rooms, L


if __name__ == '__main__':
    d, binp = sys.argv[1], sys.argv[2]
    dj = '--no-dj' not in sys.argv
    by_tpl = collections.Counter()
    bad = collections.Counter()
    tot = collections.Counter()
    for f in sorted(glob.glob(os.path.join(d, '*.json'))):
        rooms, L = check(f, binp, dj)
        tier = os.path.basename(f).split('_')[0]
        tot[tier] += 1
        if rooms:
            bad[tier] += 1
            print('%s: one-way rooms %s' % (os.path.basename(f), ', '.join('%d %s %s (%d)' % (k[0], k[1], k[2], v) for k, v in sorted(rooms.items()))))
            for k in rooms:
                by_tpl[(k[1], k[2])] += 1
    print('templates with one-way spots (levels):')
    for (k, t), n in by_tpl.most_common():
        print('  %-10s %-24s %d' % (k, t, n))
    for t in sorted(tot):
        print('%s: %d of %d levels with a one-way room' % (t, bad[t], tot[t]))
    sys.exit(1 if bad else 0)
