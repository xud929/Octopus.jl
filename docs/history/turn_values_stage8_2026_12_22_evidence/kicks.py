"""Validate the historical and current Gaussian-PIC receipt change independently.

Run from the checkout with the three archive directories (stages 0,7,8).
No changes to any archival data. The raw comparisons keep both differences.
"""
import csv, struct, sys, tomllib
from pathlib import Path
writer=csv.writer(sys.stdout, delimiter='\t',lineterminator='\n')
writer.writerow('stage pass backend precision case output kbb1 kbb2 turns'.split())
for stage,root in zip((0,7,8),sys.argv[1:],strict=True):
    for mode in ('baseline','repeat'):
        for backend in ('cpu','cuda'):
            base=Path(root)/mode/backend/'api'
            files=sorted(base.glob('GaussianPICPoissonSolver*_rank0.toml'))
            assert len(files)==8,(stage,mode,backend,len(files))
            for file in files:
                record=tomllib.loads(file.read_text())
                twin=tomllib.loads((base/file.name.removeprefix('Gaussian')).read_text())
                def hits(r,key):
                    return [e['values'] for e in r['receipts'] if e['consumer']==key]
                def cast(x):
                    return struct.unpack('f',struct.pack('f',x))[0] if record['precision']=='Float32' else x
                def calculate(i):
                    a,b=record['initial_state'][i],record['initial_state'][1-i]
                    product=cast(a['charge']*b['charge'])
                    for f in (a['r0'],b['npart'],a['mc2']):
                        product=cast(product*f)
                    return cast(product/a['E0'])
                calls=hits(record,'strong_strong_collision')
                requests=hits(record,'solver_runtime')
                reference=hits(twin,'strong_strong_collision')
                assert len(calls)==len(requests)==len(reference)==record['turns']==3
                for n,(c,r,t) in enumerate(zip(calls,requests,reference,strict=True)):
                    assert c['turn']==t['turn']==n
                    for i,key in enumerate(('kbb1','kbb2')):
                        explicit=record['case'].endswith('_explicit')
                        request=r['configuration'][key]
                        assert (request!='nothing')==explicit
                        want=request if explicit else calculate(i)
                        assert t[key]==want,(file,key,want,t[key])
                        assert c[key]==(want if stage>=7 else 'nothing'),(file,key,want,c[key])
                writer.writerow((stage,mode,backend,record['precision'],record['case'],record['output'],
                                 calls[0]['kbb1'],calls[0]['kbb2'],len(calls)))
