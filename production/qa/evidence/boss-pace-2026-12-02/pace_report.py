#!/usr/bin/env python3
"""Boss pace report: per boss/mini-boss fight length, attacks a minute, damage to the hero. Observations only."""
import json, sys, glob, os, statistics as st
def med(a): return st.median(a) if a else float('nan')
def load(root, mode):
    B={}; M={}; H={'deaths':0,'boss_deaths':{},'runs':[], 'lair_hp_in':[]}
    for d in sorted(glob.glob(os.path.join(root, mode+'*'))):
        if not os.path.isdir(d): continue
        f=os.path.join(d,'run-log.jsonl')
        if not os.path.exists(f): continue
        first={}
        for l in open(f):
            try: e=json.loads(l)
            except: continue
            ev=e.get('ev')
            if ev=='boss_end':
                if mode=='god' and e.get('run_idx',1)!=1: continue
                B.setdefault(e['boss'],[]).append(e)
            elif ev=='mini_end' and e.get('killed'):
                M.setdefault(e['kind'],[]).append(e)
            elif ev=='death':
                H['deaths']+=1; k=str(e.get('killer_id') or '?')
                H['boss_deaths'][k]=H['boss_deaths'].get(k,0)+1
            elif ev=='run_end': H['runs'].append(e)
    return B,M,H
def row(fs, hp_key='boss_hp'):
    t=[x['fight_ms']/1000 for x in fs]
    w=[x.get('winds',0)/(x['fight_ms']/60000) for x in fs if x['fight_ms']>0]
    mv=[x.get('moves',0)/(x['fight_ms']/60000) for x in fs if x['fight_ms']>0]
    tk=[x.get('taken',0) for x in fs]
    tps=[x.get('taken',0)/(x['fight_ms']/1000) for x in fs if x['fight_ms']>0]
    return len(fs),med(t),med(w),med(mv),med(tk),med(tps),med([x.get(hp_key,0) for x in fs])
for root in sys.argv[1:]:
    print('=====',root)
    for mode in ('god','honest'):
        B,M,H=load(root,mode)
        if not B and not M: continue
        print('--',mode,'bosses: n, fight s, wind-ups/min, moves/min, dmg taken, dmg/s, hp')
        for b in ['kikimora','likho','yaga','morena','gorynych','koschei']:
            if b in B: print('  %-9s n=%2d %6.1f s  winds %5.1f/min  moves %5.1f/min  taken %6.1f  %5.2f/s  hp %6.0f'%((b,)+row(B[b])))
        print('  mini-bosses')
        for k,fs in sorted(M.items()): print('  %-12s n=%2d %6.1f s  winds %5.1f/min  moves %5.1f/min  taken %6.1f  %5.2f/s  hp %6.0f'%((k,)+row(fs,'hp')))
        if mode=='honest':
            rl=[r.get('run_ms',0)/60000 for r in H['runs']]
            print('  deaths',H['deaths'],'runs',len(H['runs']),'median run min %.1f'%med(rl), 'by', sorted(H['boss_deaths'].items(), key=lambda x:-x[1])[:8])
