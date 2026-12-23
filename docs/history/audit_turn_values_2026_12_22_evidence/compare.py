import sys, numpy as np, json
P=sys.argv[1]; backend=sys.argv[2]
cases=json.load(open(P+'/cases.json'))
for name,c in cases.items():
    R=np.loadtxt(f'{P}/{name}.ref.tsv')
    for T in ('Float64','Float32'):
        A=np.loadtxt(f'{P}/{name}.{T}.{backend}.tsv')
        D=np.abs(A[:,1:]-R[:,1:]).astype(float); S=np.max(np.abs(R[:,1:]),axis=0).astype(float)
        npt=len(c['parts'])
        print(f'{name:9s} {T} max|dev| x,px,y,py,z,pz:',' '.join(f'{v:.1e}' for v in D.max(axis=0)),'| ref scale',' '.join(f'{v:.1e}' for v in S))
