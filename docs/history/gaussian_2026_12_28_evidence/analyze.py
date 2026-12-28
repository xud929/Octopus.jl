"""Read the saved campaign samples and report each regime independently."""
from pathlib import Path
from statistics import median
import csv, re
root=Path(__file__).resolve().parent
def lines(name):
    f=root/(name+'.txt')
    if not f.exists(): f=root/(name+'.log')
    return f.read_text().splitlines() if f.exists() else []
def floats(s):
    return [float(x) for x in s.split(',')]
def ratio(a,b):
    pairs=[x/y for x,y in zip(a,b,strict=True)]
    return (round(median(pairs),4), round(min(pairs),4),round(max(pairs),4))
def weak(name):
    text=lines(name)
    if not text or not text[-1].startswith('# U2 completed'): return
    rows=[l.split('\t') for l in text if l.startswith(('W/','survey/'))]
    assert len(rows)==sum(l.startswith('# control ') for l in text)
    assert len(rows)==sum(' lost=0 ' in l for l in text)
    assert all(len(floats(r[8]))==9 for r in rows)
    print(name,len(rows),'matched repeats')
    for a in rows:
        if a[1]!='standard': continue
        b=next(r for r in rows if r[0]==a[0] and r[1]=='candidate' and r[2]==a[2])
        k=9 if 'gpu' in name else 8
        x,y=floats(a[k]),floats(b[k])
        print(a[0],a[2],*(round(median(v),4) for v in (x,y)),ratio(y,x),'bytes',a[7],b[7])
    return rows
def fields():
    r=[l.split(',') for l in lines('fields') if l.startswith('Float')]
    for t,arm,n in sorted(set(tuple(row[:3]) for row in r)):
        sel=[row for row in r if row[:3]==[t,arm,n] and row[3].endswith('/inside')]
        print('fields',t,arm,n,sum(int(row[4]) for row in sel),*[f'{max(float(row[j]) for row in sel):.4g}' for j in range(5,10)])
def live(name):
    text=lines(name)
    assert any('U3 physics screen Bool[1, 1, 1, 1]' in s for s in text)
    for case in ('control','candidate'):
        rows=[l for l in text if l.startswith(case+' ')]
        assert len(rows)==4 and all('accepted = true' in l for l in rows)
        for key in ('coord','emit','tune','lum'):
            v=[float(x) for l in rows for nums in re.findall(key+r' = \(?([.e\d+-]+(?:, [.e\d+-]+)*)',l) for x in nums.split(', ')]
            print(name,case,key,max(v))
    for row in text:
        if row.startswith('timing') and 'clock = :wall' in row: print(row)
def order():
    rows=[l.split('\t') for l in lines('horner-order') if '\t' in l]
    for e in ('0.001','0.01'):
        for sorted_ in ('false','true'):
            print('H',e,sorted_,[round(median(float(a[6]) for a in rows if a[1:4]==[m,e,sorted_]),4) for m in ('tree','q','tu','uq')])
def regions():
    samples=[l.split('\t') for l in lines('regions') if '\t' in l]
    assert len(samples)==72
    for e,k in sorted({(r[2],r[3]) for r in samples}):
        print("homogeneous",e,k,[round(median(float(a[6]) for a in samples if a[1:4]==[m,e,k]),4)
                                  for m in ('tree','q','tu','uq')])
def pair():
    data=list(csv.DictReader(lines("pair")))
    for n in sorted(set(x['particles'] for x in data),key=int):
        assert len(set((x['sha256'],x['luminosity']) for x in data if x['particles']==n))==1
        for arm in ['1','2']:
            rows=[x for x in data if x['particles']==n and x['arm']==arm and int(x['round'])>2]
            times=[float(x['seconds'])*1000 for x in rows]
            print("allocation",n,arm,*[round(y(times),4) for y in (min,median,max)],min(int(x['bytes']) for x in rows))
def forecast():
    import ast
    t=lines('fit-final')
    c=[ast.literal_eval(l.split(' = ',1)[1]) for l in t if l.startswith('v.call_seconds')]
    for k,fit in enumerate(l for l in t if l.startswith("v.fit = ")):
        if k>1:break
        m=re.search(r'setup_seconds = (.*?), slope_seconds = (.*?), slope_range = (.*?)\), resolved = (\w+)',fit)
        a,b=map(float,m.groups()[:2])
        held=median(c[4+k])
        pred=a+6*b
        print("forecast", k, a,b,pred,held,(pred/held-1)*100)
def delayed():
    rows=list(csv.DictReader(lines('delay-matched')[1:]))
    for turns in ('1','10'):
        r=[l for l in rows if l['turns']==turns and l['block']!='0']
        assert len(r)==56
        for k in list(r[0])[3:]:
            x=[float(l[k]) for l in r]
            print('delay',turns,k,round(median(x),5),round(max(x),5))
def long(name):
    text=lines(name)
    for l in text:
        if l.startswith('result '):assert 'screen = true' in l
        if l.startswith('summary '):print(name,l)
    assert sum(l.startswith('result ') for l in text)==8
if __name__=='__main__':
    fields()
    order()
    regions()
    pair()
    forecast()
    delayed()
    for key in ('live-cpu','live-cuda','live16-cpu','live16-gpu'):live(key)
    for key in ('long-current','long-gpu','long16-cpu','long16-gpu'):long(key)
    for key in ('weak-current','weak-gpu2','weak16-cpu','weak16-gpu'):weak(key)
