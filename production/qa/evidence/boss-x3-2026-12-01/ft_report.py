import sys,json,glob,os
for d in sorted(glob.glob(sys.argv[1]+'/s*/')):
    print('==',os.path.basename(d.rstrip('/')))
    for l in open(d+'run-log.jsonl'):
        e=json.loads(l); ev=e.get('ev') or e.get('type') or e.get('event')
        if ev in ('lair_enter','boss_end','facetank_dead','death','assist'):
            keep={k:e.get(k) for k in ['boss','loc','hp_in','max_hp','fight_ms','taken','fight_assist','t_s','boss_hp_frac','phase','phase_reached','why','reason','what'] if e.get(k) is not None}
            if ev=='boss_end': keep['hurt_by']={k:round(v) for k,v in (e.get('hurt_by') or {}).items()}
            print(' ',ev,keep)
