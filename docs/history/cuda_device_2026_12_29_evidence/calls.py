"""Compare cold branch splits to the restored and fresh-process W lens."""
from pathlib import Path
from statistics import median
import sys
D=Path(__file__).resolve().parent
def run(tag):
    assert (D/(tag+".run")).read_text().splitlines()[-1]=="exit 0"
    return (D/(tag+".tsv")).read_text().splitlines()
control={}
for s in run("first-start-weak-cuda"):
    if s.startswith("# case "):
        _,_,fixture,digest,*_=s.split()
    if s.startswith("# control (false, false)") and fixture.startswith("W/") and fixture.endswith("/Float64"):
        control[fixture]=digest[6:],s.split(" digest=")[1].split(" lost=0 lum=")
resources={}
ref={}
data={}
for s in run(sys.argv[1]):
    if s.startswith("fixture "):
        _,k,a,b,h,r=s.split(" ",5)
        name="W/"+("flat" if a=="true" else "round")+"/cross/"+("sorted" if b=="true" else "mixed")+"/Float64"
        assert control[name][0]==h
        resources[k,a,b]=name,r
    if '\t' in s:
        k,a,b,d,l,u,w,size,times,walls=s.split('\t')
        name,r=resources[k,a,b]
        same=[d,l]==control[name][1]
        assert k not in ("start","restored") or same
        u,w=float(u),float(w)
        t=list(map(float,times.split(',')))
        assert len(t)==9 and median(t)==u and median(map(float,walls.split(',')))==w
        if k=="start":
            ref[name]=u
        assert (k,name) not in data
        data[k,name]=same,r,u,w,size,min(t),max(t)
assert len(data)==len(resources)==7*len(ref)==28
print("variant fixture identical resources device [range] ns change % wall ns bytes")
for (k,n),(same,r,u,w,b,lo,hi) in data.items():
    print(k,n,same,r,"%.3f [%.3f,%.3f] %+.2f %.3f"%(u,lo,hi,100*(u/ref[n]-1),w),b)
