"""Verify matching kernel choices and endpoints before comparing host costs."""
from pathlib import Path
from collections import defaultdict
from statistics import median
import ast,re,sys
D=Path(__file__).resolve().parent
def load(tag):
    assert (D/(tag+'.run')).read_text().splitlines()[-1]=='exit 0',tag
    receipt,resources,digests,prepare,device={},{},{},{},{}
    data=defaultdict(dict)
    for line in (D/(tag+'.tsv')).read_text().splitlines():
        if line.startswith('cold '):
            key=line.split()[1]
            receipt[key]=line[line.index('(threads ='):]
        if line.startswith('resources '):
            resources[line.split()[1]]=line.split('[',1)[1]
        if line.startswith('digests '):
            _,case,count,rep,payload=line.split(' ',4)
            val=re.findall(r'[0-9a-f]{64}',payload)
            assert len(val)==2 and digests.setdefault((case,count),val)==val
        if line.startswith('setup ') and ' prepare ' in line:
            key=line.split()[1]
            vals=ast.literal_eval(line.split(' prepare ',1)[1])
            assert len(vals)==11
            prepare[key]=median(x[0]/1e3 for x in vals),min(x[1] for x in vals)
        if line.startswith('kernels '):
            _,key,n,s=line.split(' ',3)
            v=ast.literal_eval(s)
            assert len(v)==7*int(n)
            device[key]=median(sum(v[i:i+int(n)]) for i in range(0,len(v),int(n)))
        if line.startswith('window\t'):
            _,k,t,j,arm,*x=line.split()
            if j!='0':
                key=(k+'/'+arm,int(t))
                assert j not in data[key]
                data[key][j]=list(map(float,x))
    assert receipt.keys()==resources.keys()==prepare.keys()==device.keys()
    assert len(data)==3*len(receipt)==2*len(digests) and all(len(v)==7 for v in data.values())
    return receipt,resources,digests,prepare,device,data
for tag in sys.argv[1:]:
    a,b=load(tag),load(tag+'-fixed')
    assert a[:3]==b[:3]
    assert a[-1].keys()==b[-1].keys()
    print(tag,'identical launches and resources',len(a[0]),'matched endpoint hashes',len(a[2])*2)
    print('label/arm prep us, min B, kernel us, complete window change % at 1/6/24, one-turn old/new us [range], min B, total JIT and GC s')
    for k in a[0]:
        def costs(x,t):
            items=x[-1][k,t].values()
            v=[s[0]*1e6 for s in items]
            return (median(v),min(v),max(v),int(min(s[1] for s in items)),sum(s[2] for s in items),sum(s[3] for s in items))
        old,new=costs(a,1),costs(b,1)
        changes=[100*(costs(b,t)[0]/costs(a,t)[0]-1) for t in (1,6,24)]
        print(k,*(round(v,2) for v in (*a[3][k],*b[3][k],a[4][k],b[4][k],*changes)),
              '%.1f [%.1f,%.1f] %.1f [%.1f,%.1f]'%(*old[:3],*new[:3]),
              *old[3:],*new[3:])
