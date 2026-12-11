import csv, math
for o in (2, 4):
    rows = []
    for f in (f'surv_o{o}', f'survm_o{o}'):
        rows += list(csv.DictReader(open(f'/tmp/claude-octopus-s9d/FX1/out/{f}.tsv'), delimiter='\t'))
    N = 2000
    dead = lambda r: int(r['alive64']) < N or int(r['alive32']) < N
    dk = [r for r in rows if r['route'] == 'drift_kick']
    dd = [r for r in dk if dead(r)]
    dm = lambda r: max(float(r['dep_px']), float(r['angle']) * float(r['dep_x']))
    fin = [dm(r) for r in dd if math.isfinite(dm(r))]
    live = [dm(r) for r in dk if not dead(r)]
    livefin = [x for x in live if math.isfinite(x)]
    print(f'order {o}: instances {len(rows)}, drift-kick route {len(dk)}, dead {len(dd)} (finite departure {len(fin)}, min {min(fin) if fin else None}),'
          f' living {len(live)} (finite {len(livefin)}, max {max(livefin):.4f}), living with departure > 0.5: {sum(x > 0.5 for x in livefin)}')
    exdead = sum(1 for r in dd if int(r['exact64']) < N)
    print(f'   dead whose :exact twin dies too: {exdead}; measured classes on 2f4c92c among the dead: {sum(r["measured"] == "true" for r in dd)}')
