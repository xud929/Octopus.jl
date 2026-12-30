"""Summarize W and the branch placement experiment using identical input hashes."""
import sys,re
from pathlib import Path
from statistics import median
folder=Path(__file__).resolve().parent
def read(tag):
    lines=(folder/(tag+'.tsv')).read_text().splitlines()
    assert "# U2 completed" in lines,tag
    rows={}
    inputs={}
    resources={}
    outputs={}
    for l in lines:
        if l.startswith('# case '):
            case,digest=l.split()[2:4]
            assert case not in inputs
            inputs[case]=digest
        if l.startswith('# kernel (false, '):
            resources[case,'fused' if '(false, true)' in l else 'isolated']=l.split('local_B=')[1]
        if l.startswith('# control (false, '):
            key=(case,'fused' if '(false, true)' in l else 'isolated')
            assert ' lost=0 ' in l
            outputs[key]=l.split(' digest=')[1]
        if not l.startswith('W/'):continue
        fixture,method,path,n,turns,wall,dev,size,ws,gs,alloc=l.split('\t')
        if method!='standard':continue
        assert int(n)==131072 and turns=='3'
        x=list(map(float,gs.split(',')))
        assert len(x)==9 and median(x)==float(dev)
        rows[fixture,path]=(x,float(wall),int(float(size)))
    assert set(rows)<=set(resources)==set(outputs)
    return rows,inputs,resources,outputs
data=[read(arg) for arg in sys.argv[1:]]
common=set.intersection(*(set(z[0]) for z in data))
assert len(common) in (8,16)
for f,p in sorted(common):
    assert len({z[1][f] for z in data})==1
    print(f,p)
    for name,(rows,inputs,resources,outputs) in zip(sys.argv[1:],data):
        x,wall,size=rows[f,p]
        print(name,'device %.4f [%.4f,%.4f] wall %.4f B %d'%(median(x),min(x),max(x),wall,size),
              'ratio to repaired %.4f'%(median(x)/median(data[1][0][f,p][0])),
              'same output',outputs[f,p]==data[1][-1][f,p],resources[f,p])
