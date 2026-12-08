"""QA reachability of graph levels (bot review 2026-11-28).
Feeds each dumped level (tests/integration/qa/level_dump.tscn) to reach_sim (hero jump
physics on the grid) and checks, from the start P: every fork gate G, every trail
shrine H, every pack E of a shrine room, and the lair door L are reachable; and
from each trail's shrine the lair door is still reachable (no dead end after a gate).
Observations, not verdicts: a miss is a candidate to look at in the game.
Usage: python3 reach.py <levels dir> <reach_sim binary> [--no-dj]"""
import json, sys, glob, subprocess, collections, os
T = json.load(open(os.path.join(os.path.dirname(__file__), '../../assets/data/tuning.json')))
lv = T.get('level', {})
def args(dj):
    return [str(x) for x in (T['run_speed'], T['gravity'], T['jump_speed'], T['max_fall'], T['jump_cut_gravity'],
            T['air_jump_mult'], T['dash_speed'], T['dash_time'], T['accel_air'], lv.get('bog_jump_cells', 2), 1 if dj else 0)]
def graph(level, binp, dj):
    inp = "%d %d\n%s\n" % (level['cols'], level['rows'], "\n".join(level['grid']))
    out = subprocess.run([binp] + args(dj), input=inp, capture_output=True, text=True).stdout
    nodes = set(); adj = collections.defaultdict(set)
    for ln in out.splitlines():
        p = ln.split()
        if p[0] == 'N': nodes.add((int(p[1]), int(p[2])))
        else: adj[(int(p[1]), int(p[2]))].add((int(p[3]), int(p[4])))
    return nodes, adj
def bfs(adj, start):
    seen = {start}; q = collections.deque([start])
    while q:
        n = q.popleft()
        for m in adj[n]:
            if m not in seen: seen.add(m); q.append(m)
    return seen
def node_for(nodes, c, radius=2):
    """standing nodes near mark cell c (marks sit in the air cell above the floor)."""
    x, y = c; out = []
    for dy in range(-1, 4):
        for dx in range(-radius, radius + 1):
            if (x + dx, y + dy) in nodes: out.append((x + dx, y + dy))
    return out
def check(path, binp, dj=True):
    L = json.load(open(path)); nodes, adj = graph(L, binp, dj)
    marks = L['marks']; probs = []
    P = [m for m in marks if m['ch'] == 'P']
    if not P: return ['no start P'], L
    st = node_for(nodes, P[0]['c'])
    if not st: return ['start P %s has no floor' % P[0]['c']], L
    seen = bfs(adj, st[0])
    def reach(m, from_set):
        return any(n in from_set for n in node_for(nodes, m['c']))
    shrine_rooms = set(L['shrines'])
    lair = [m for m in marks if m['ch'] == 'L']
    for m in marks:
        # an H outside a shrine room (the fork idol) is scenery: no reward, not checked
        if m['ch'] in 'GL' or (m['ch'] in 'HE' and (m['room'] in shrine_rooms or m['room'] == L.get('lairgate'))):
            if not reach(m, seen):
                rm = L['rooms'][m['room']]
                probs.append('%s at cell %s room %d (%s %s) unreachable from start' % (m['ch'], m['c'], m['room'], rm['kind'], rm['id']))
    # from each shrine on, the lair must stay reachable
    if lair:
        for m in marks:
            if m['ch'] == 'H' and reach(m, seen):
                s2 = bfs(adj, node_for(nodes, m['c'])[0])
                if not reach(lair[0], s2):
                    rm = L['rooms'][m['room']]
                    probs.append('DEAD END: from shrine H %s room %d (%s %s) the lair door cannot be reached' % (m['c'], m['room'], rm['kind'], rm['id']))
    return probs, L
if __name__ == '__main__':
    d, binp = sys.argv[1], sys.argv[2]; dj = '--no-dj' not in sys.argv
    tot = collections.Counter(); bad = collections.Counter()
    for f in sorted(glob.glob(os.path.join(d, '*.json'))):
        probs, L = check(f, binp, dj)
        tier = os.path.basename(f).split('_')[0]; tot[tier] += 1
        if probs:
            bad[tier] += 1
            print('%s: %d problems' % (os.path.basename(f), len(probs)))
            for p in probs[:12]: print('   ', p)
    for t in sorted(tot): print('%s: %d of %d levels with a problem' % (t, bad[t], tot[t]))
