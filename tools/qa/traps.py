"""QA trap zones (bot review 2026-11-28): standing spots the hero can reach from the
start but from which the lair door can no longer be reached (a pit with no way out =
a softlock unless something kills the hero). Grouped by room template.
Usage: python3 traps.py <levels dir> <reach_sim> [--no-dj]"""
import sys, os, glob, json, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import reach
def rev_bfs(adj, goals):
    radj = collections.defaultdict(set)
    for a, bs in adj.items():
        for b in bs: radj[b].add(a)
    seen = set(goals); q = collections.deque(goals)
    while q:
        n = q.popleft()
        for m in radj[n]:
            if m not in seen: seen.add(m); q.append(m)
    return seen
def room_of(L, n):
    for i, r in enumerate(L['rooms']):
        if r['x'] * 16 <= n[0] < (r['x'] + r['w']) * 16 and r['y'] * 9 <= n[1] - 1 < (r['y'] + r['h']) * 9:
            return i
    return -1
if __name__ == '__main__':
    d, binp = sys.argv[1], sys.argv[2]; dj = '--no-dj' not in sys.argv
    by_tpl = collections.Counter(); lv_tpl = collections.defaultdict(set); examples = {}
    nlev = 0; bad_lev = 0
    for f in sorted(glob.glob(os.path.join(d, '*.json'))):
        L = json.load(open(f)); nodes, adj = reach.graph(L, binp, dj); nlev += 1
        P = [m for m in L['marks'] if m['ch'] == 'P'][0]; lair = [m for m in L['marks'] if m['ch'] == 'L'][0]
        fwd = reach.bfs(adj, reach.node_for(nodes, P['c'])[0])
        back = rev_bfs(adj, reach.node_for(nodes, lair['c']))
        trap = [n for n in fwd if n not in back]
        rooms = collections.Counter(room_of(L, n) for n in trap)
        if trap: bad_lev += 1
        for ri, cnt in rooms.items():
            tid = L['rooms'][ri]['id'].replace('~m', '') if ri >= 0 else '?'
            by_tpl[tid] += 1; lv_tpl[tid].add(os.path.basename(f))
            if tid not in examples:
                ex = [n for n in trap if room_of(L, n) == ri][0]
                examples[tid] = (os.path.basename(f), ex, cnt)
    print('%d levels, %d with trap spots' % (nlev, bad_lev))
    for tid, c in by_tpl.most_common():
        print('%-22s in %3d levels  e.g. %s node %s (%d spots)' % (tid, len(lv_tpl[tid]), *examples[tid]))
