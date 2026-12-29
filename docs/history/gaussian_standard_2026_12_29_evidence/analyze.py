"""Check the warm samples, input digests, coverage and physics screens.
Run with Python 3.10+ in the project root. Timings across revisions are
separate runs. Ratios within one run use corresponding repetitions.
"""
import csv, re, math, sys
from collections import defaultdict
from pathlib import Path
from statistics import median
D=Path(__file__).resolve().parent
def lines(name):
    return (D/(name+'.txt')).read_text().splitlines()
def summary(x):
    return '/'.join(f'{f(x):.5g}' for f in (median,min,max))
def nums(s): return list(map(float,s.split(',')))
def maxima(rows):
    assert rows and all(math.isfinite(x) for r in rows for x in r)
    return ' '.join(f'{max(v):.5g}' for v in zip(*rows,strict=True))
def weak(tag,dev):
    rows=lines(tag+'-weak-'+dev)
    assert '# U2 completed' in rows
    data={}
    digests={}
    for l in rows:
        if l.startswith('# case '):
            fixture,sha=l.split()[2:4]
            assert fixture not in digests
            digests[fixture]=sha
        if not l.startswith(('W/','survey/')): continue
        case,method,path,n,turns,wall,gpu,size,ws,gs,alloc=l.split('\t')
        samples=nums(gs if dev=='cuda' else ws)
        assert median(samples)==float(gpu if dev=='cuda' else wall)
        assert len(samples)==len(nums(alloc))==9 and median(nums(alloc))==float(size)
        assert int(n)==(131072 if dev=='cuda' else 16384)
        assert int(turns)==(3 if case.startswith('W/') else 1)
        key=case,path,method
        assert key not in data
        data[key]=samples,float(size)
    assert len(digests)==24 and len(data)==64
    assert len(data)==sum(l.startswith('# control ') and 'lost=0' in l for l in rows)
    return digests,data
def compare(tag1,tag2,dev):
    d1,a=weak(tag1,dev)
    d2,b=weak(tag2,dev)
    assert d1==d2 and a.keys()==b.keys()
    print('weak',dev,tag1,tag2,'ns/particle-turn median/min/max, bytes, median ratio, disjoint ranges')
    for k in sorted(a):
        x,m=a[k]
        y,n=b[k]
        print(*k,summary(x),summary(y),int(m),int(n),round(median(y)/median(x),4),
              'faster' if max(y)<min(x) else 'slower' if max(x)<min(y) else 'overlap')
    for (fixture,path,method),(x,m) in sorted(b.items()):
        if method!='standard': continue
        y,_=b[fixture,path,'candidate']
        print('paired',dev,fixture,path,'quadrature/standard',summary([v/u for u,v in zip(x,y,strict=True)]))
def long_live(tag,dev):
    long_tag=tag.removeprefix('repeat-') if dev=='cuda' else tag
    long=lines(f'{long_tag}-long-{dev}')
    live=lines(f'{tag}-live-{dev}')
    records=[l for l in long if l.startswith('result ')]
    assert len(records)==8 and all('losses = 0, screen = true' in l for l in records)
    assert any('U3 physics screen Bool[1, 1, 1, 1]' in l for l in live)
    assert sum(l.startswith('actual ') and 'requested = :quadrature, field_evaluator = :quadrature' in l for l in live)==4
    assert sum(l.startswith('actual ') and 'requested = :standard, field_evaluator = :standard' in l for l in live)==8
    for prefix in ('control','candidate'):
        group=[l for l in live if l.startswith(prefix+' ')]
        assert len(group)==4 and all('accepted = true' in l and l.count('losses = (0, 0)')==2 for l in group)
        if prefix=='candidate': records+=group
    for src,rows in (('long',records[:8]),('live',records[8:])):
        vals=[]
        for key,limit in zip(('coord','emit','lum','tune'),(1e-6,1e-7,1e-7,1e-8),strict=True):
            numbers=[v for l in rows for s in re.findall(r'\b'+key+r' = \(?([.e\d+-]+(?:, [.e\d+-]+)*)',l) for v in nums(s)]
            assert numbers and max(numbers)<=limit
            vals.append(max(numbers))
        if src=='live' or tag==long_tag: print(tag,dev,src,'coord emit lum tune',*vals)
    for method in ('Standard','Variant'):
        errors=[nums(re.search(r'err = \(([^)]+)',l)[1]) for l in live if l.startswith('addback (id = :'+method)]
        assert len(errors)==12 and max(map(max,errors))<1e-10
        print(tag,dev,method,'add-back',maxima(errors))
    inputs=[]
    samples=defaultdict(list)
    allocs=defaultdict(list)
    for l in long:
        if l.startswith('case '):
            flat=l.split()[1]
            inputs.append(l.split()[2])
        if l.startswith('sample '):
            r,method,path,t,b=re.match(r'sample \((\d+), \((\w+), (\w+)\), ([^,]+), (\d+)',l).groups()
            if r=='0':continue
            k=('W128',flat,method,path)
            samples[k].append(1000*float(t))
            allocs[k].append(int(b))
    for l in live:
        if l.startswith('initial '):inputs.append(l.split(') ')[1].split()[0])
        if not l.startswith('sample '):continue
        kind,regime,method,n,r,t=re.match(r'sample \(kind = :(\w+), regime = :(\w+)\) \(id = :(\w+), turns = (\d+), r = (\d+), wall = ([^,]+)',l).groups()
        k=(kind+n,regime,method,'wall')
        samples[k].append(float(t)*1000/int(n))
        allocs[k].append(int(re.search(r'bytes = (\d+)',l)[1]))
    assert len(samples)==24 and len(inputs)==6
    for k in sorted(samples):
        x=samples[k]
        assert len(x)==7
        if tag==long_tag or k[0]!='W128': print(tag,dev,*k,'ms/turn',summary(x),'median bytes/window',median(allocs[k]))
    return inputs
def accuracy():
    for tag in ('before','after'):
        for method in ('standard','candidate'):
            run=lines(f'{tag}-windows-{method}')
            cases=[l for l in run if l.startswith('case ')]
            assert len(cases)==14 and all('verified=true violations=String[]' in l for l in cases)
            rows=[l.split('\t') for l in run if l.startswith(method+'\t')]
            assert len(rows)==84
            print(tag,method,'400 max CPU CUDA cross',maxima([list(map(float,r[3:6])) for r in rows]))
            print(*[l for l in run if 'alpha (F-118)\tpx' in l])
        for l in lines(tag+'-witness'):
            if ',py,' in l: print(tag,'2000',l)
    previous=None
    for tag in ('before','after'):
        raw=lines(tag+'-fields')
        inputs=[l.split('sha256=')[-1] for l in raw if l.startswith('# Float')]
        assert len(inputs)==2 and all(len(v)==64 for v in inputs)
        if previous is not None: assert previous==inputs
        previous=inputs
        fields=[r for r in csv.reader(raw) if r and r[0].startswith('Float')]
        for precision in ('Float32','Float64'):
            cells=[]
            for order in ('0','16','24'):
                rows=[r for r in fields if r[:2]==[precision,order]]
                cells.append([(r[2],r[3]) for r in rows])
                for label,setrows in [('all',rows),('near',[r for r in rows if r[2] in ('blend','near','2mm')])]:
                    print(tag,precision,order,label,sum(int(r[3]) for r in setrows),maxima([list(map(float,r[4:])) for r in setrows]))
            assert cells[0]==cells[1]==cells[2]
    for file in ('edgecheck','draft-endpoint'):
        rows=list(csv.reader(lines(file)))
        for marker in (['eta','q'] if file=='edgecheck' else ['Float64','Float32']):
            data=[r for r in rows if r and r[0]==marker and (file=='edgecheck' or r[1]=='16') and float(r[-5])==(1e-3 if marker=='Float32' else 1e-5)]
            print('trace',marker,len(data),maxima([list(map(float,r[-4:])) for r in data]))
    ad=[r for r in csv.reader(lines('fixed-residual')) if r and r[0]=='peakAD']
    assert len(ad)==140
    print('max AD',maxima([list(map(float,r[4:])) for r in ad]))
def stores():
    def numbers(l,key):
        return [float(x.replace('f','e')) for x in re.findall(r'[-+]?\d+\.\d+(?:[ef][-+]?\d+)?',l.split(key+' = ')[1].split(', standard = ')[0].split(', lum = ')[0])]
    rows=[l for l in lines('after-float32-check') if l.startswith('(family = ')]
    assert len(rows)==36 and all('precision = Float32' in r for r in rows)
    for strength in ('1.0e-12','1.0e-10'):
        a=[l for l in rows if 'strength = '+strength in l]
        assert len(a)==18
        assert all(len(numbers(l,'change'))==12 for l in a)
        print('Float32',strength,len(a),'distinct',sum('moved = true' in l for l in a),
              'largest normalized difference',max(max(numbers(l,'change')) for l in a),
              'relative luminosity',max(max(numbers(l,'lum')) for l in a))
    for trace in lines('after-store32'):
        if not trace.startswith('(strength = '):continue
        expected=trace.split(', standard = ')[1]
        assert any(l.endswith(expected) and 'GaussianPIC' in l and 'gpu = false' in l and
                   'route = NamedTuple()' in l and 'longitudinal = false' in l for l in rows)
        print('paired stores verified',trace.split(', standard = ')[0])

if __name__=='__main__':
    for dev in ('cpu','cuda'):
        compare('repeat-before','repeat-after',dev) if dev=='cpu' else compare('before','after',dev)
        inputs=long_live('before',dev)
        if dev=='cpu':
            compare('repeat-before','universal',dev)
            assert inputs==long_live('universal',dev)
        compare('repeat-before' if dev=='cpu' else 'before','alt',dev)
        for name in ('after','repeat-before','repeat-after','alt'):
            assert inputs==long_live(name,dev)
    accuracy()
    stores()
