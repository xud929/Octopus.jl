"""Recompute field maxima, trajectory changes and paired cost summaries.
Run with Python 3.10 or newer in the project root. All inputs are local.
"""
from pathlib import Path
import csv, math, re
from statistics import median
from collections import defaultdict
import runpy

root=Path(__file__).resolve().parent
def lines(n):
    return (root/(n+'.txt')).read_text().splitlines()

def maxima(rows):
    assert rows and all(math.isfinite(x) for row in rows for x in row)
    return ' '.join(f'{max(col):.5g}' for col in zip(*rows,strict=True))

def numerics():
    data=[r for r in csv.reader(lines('fields')) if r[0].startswith('Float')]
    print('field maxima CPU Krel Kabs P L H chain, CUDA Krel Kabs P L chain, device difference')
    for t in ('Float64','Float32'):
        sets={}
        for n in ('0','16','24'):
            a=[r for r in data if r[:2]==[t,n]]
            sets[n]=[(s[2],int(s[3])) for s in a]
            print(t,n,sum(i for _,i in sets[n]),maxima([list(map(float,r[4:])) for r in a]))
        assert sets['0']==sets['16']==sets['24']
    for label in ('standard','candidate'):
        source=lines('windows-'+label)
        cases=[l for l in source if l.startswith('case ')]
        assert len(cases)==14 and all('verified=true violations=String[]' in s for s in cases)
        rows=[l.split('\t') for l in source if l.startswith(label+'\t')]
        assert len(rows)==6*len(cases)
        print('reader',label,len(cases),'max cpu cuda cross',maxima([list(map(float,r[3:6])) for r in rows]))
    old=[l for l in lines('oldwitness') if l.startswith('standard,')]
    assert old and old==[l for l in lines('witness') if l.startswith('standard,')]
    for l in lines('witness'):
        if ',py,' in l: print('witness',l)
    endpoints=[r for r in csv.reader(lines('endpoint')) if r[0].startswith('Float')]
    for label in sorted({(r[0],r[1],r[4]) for r in endpoints}):
        group=[r for r in endpoints if (r[0],r[1],r[4])==label]
        assert len(group)==8
        print("endpoint",*label,maxima([list(map(float,r[5:])) for r in group]))
    edges=[r for r in csv.reader(lines('redges')) if r[0] in ('standard','gl16','gl24')]
    for method in ('standard','gl16','gl24'):
        records=[r for r in edges if r[0]==method]
        assert len(records)==154
        print('edge',method,maxima([list(map(float,r[3:])) for r in records]))
    ad=[r for r in csv.reader(lines('residual')) if r[0]=='peakAD']
    assert len(ad)==42
    print('peak AD standard and quadrature',maxima([list(map(float,r[4:])) for r in ad]))

def cost():
    # Reuse the prior study's reader on its unchanged timing formats.
    a=runpy.run_path(str(root.parent/'gaussian_2026_12_28_evidence'/'analyze.py'))
    a['lines'].__globals__['root']=root
    for backend in ('cpu','gpu'):
        micro=[l.split('\t') for l in lines('panel-'+backend) if l.startswith('Float')]
        assert len(micro)==24
        for row in micro:
            assert len(row[9].split(','))==9 and float(row[8])==median(map(float,row[9].split(',')))
            print('field ns',backend,*row[:4],round(float(row[8]),4), 'bytes',row[6])
        name='weak-'+backend
        assert len(a['weak'](name))==64
        name='long-'+backend
        a['long'](name)
        observations=[l for l in lines(name) if l.startswith('result ')]
        for key in ('coord','emit','tune','lum'):
            values=[float(x) for line in observations for nums in re.findall(key+r' = \(?([.e\d+-]+(?:, [.e\d+-]+)*)',line) for x in nums.split(', ')]
            print(name,key,max(values))
        data=defaultdict(list)
        for line in lines(name):
            if line.startswith('case '): case=line.split()[1]
            if line.startswith('sample '):
                rep,alt,fused,wall,alloc=re.match(r'sample \((\d+), \((\w+), (\w+)\), ([^,]+), (\d+)',line).groups()
                if int(rep): data[case,fused,alt].append((float(wall),int(alloc)))
        assert len(data)==8
        for (case,fused,alt),v in data.items():
            if alt=='true':continue
            w=data[case,fused,'true']
            assert len(v)==len(w)==7
            print(name,case,'fused='+fused,'paired ratio',a['ratio']([x for x,_ in w],[x for x,_ in v]),
                  'median bytes',median(y for _,y in v),median(y for _,y in w))
        name='repeat-live-cpu' if backend=='cpu' else 'live-gpu'
        live=lines(name)
        assert sum(l.startswith('sample ') for l in live)==112
        assert sum('requested = :quadrature, field_evaluator = :quadrature' in l for l in live)==4
        a['live'](name)
        for label in ('Standard','Variant'):
            errors=[list(map(float,re.search(r'err = \(([^)]+)',l)[1].split(','))) for l in live
                    if l.startswith('addback (id = :'+label)]
            assert len(errors)==12
            print('add-back',backend,label,maxima(errors))
def stores():
    def numbers(l,key):
        return [float(x.replace('f','e')) for x in re.findall(r'[-+]?\d+\.\d+(?:[ef][-+]?\d+)?',l.split(key+' = ')[1].split(', standard = ')[0].split(', lum = ')[0])]
    rows=[l for l in lines('precision') if l.startswith('(family = ')]
    assert len(rows)==36 and all('precision = Float32' in r for r in rows)
    for strength in ('1.0e-12','1.0e-10'):
        a=[l for l in rows if 'strength = '+strength in l]
        assert len(a)==18
        assert all(len(numbers(l,'change'))==12 for l in a)
        print('Float32',strength,len(a),'distinct',sum('moved = true' in l for l in a),
              'largest normalized difference',max(max(numbers(l,'change')) for l in a),
              'relative luminosity',max(max(numbers(l,'lum')) for l in a))
    for trace in lines('store32-checked'):
        if not trace.startswith('(strength = '):continue
        expected=trace.split(', standard = ')[1]
        assert any(l.endswith(expected) and 'GaussianPIC' in l and 'gpu = false' in l and
                   'route = NamedTuple()' in l and 'longitudinal = false' in l for l in rows)
        print('paired stores verified',trace.split(', standard = ')[0])
def probes():
    from runpy import run_path
    mode,blocks,fixtures=run_path(str(root/'U1'/'sequence.py'))['read'](root/'sequence.txt')
    for fixture in fixtures:
        samples=[median(x['outside'] for x in arm[fixture]) for arm in blocks.values()]
        print("host overhead",fixture,min(samples),max(samples),max(samples)-min(samples))
    for name,measure in [('sequence','outside'),('plain','wall_ms')]:
        _,blocks,fixtures=run_path(str(root/'U1'/'sequence.py'))['read'](root/(name+'.txt'))
        for f in fixtures:
            spreads=[]
            for v in {variant for _,variant in blocks}:
                values=[median(row[measure] for row in arm[f]) for (_,variant),arm in blocks.items() if variant==v]
                spreads.append((max(values)-min(values),v,min(values),max(values)))
            print(name,'greatest within-variant spread',f,max(spreads))
    for experiment in ('spills','spills64'):
        digests=defaultdict(set)
        for line in lines(experiment):
            row=line.split('\t')
            if len(row)!=9: continue
            variant,T,flat,fused,reg,local,t,values,digest=row
            digests[T,flat,fused].add(digest)
            samples=list(map(float,values.split(',')))
            assert len(samples)==9 and median(samples)==float(t)
            print("inlining",variant,T,flat,fused,reg,local,round(float(t),4))
        assert len(digests)==4 and all(len(x)==1 for x in digests.values())
    assert len([l for l in lines('resources') if l.startswith('kick resources')])==8

if __name__=='__main__':
    numerics()
    cost()
    probes()
    stores()
