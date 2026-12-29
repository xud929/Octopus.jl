"""Print two independent CFG facts per inlined site from CUDA.jl's sm_89 SASS.
Given H's or rejoin's SASS files, find the remote-argument comparison, the
entry labels to that block and any sync immediately before that comparison.
"""
import re
from pathlib import Path
from sys import argv

def inspect(path):
    instr=[(n,s.strip()) for n,s in enumerate(Path(path).read_text().splitlines(),1)
           if s.strip() and not s.startswith(';')]
    cf=[i for i,(n,s) in enumerate(instr) if re.search(r'DSETP\..*?, 20000, PT',s)]
    assert len(cf)==4
    for i in cf:
        labels=[]
        sync=[]
        while i:
            i-=1
            n,s=instr[i]
            if s.startswith('.L_x_'):
                labels.append(s.rstrip(':'))
            elif s.startswith('BSYNC'):
                sync.append(s.split()[1])
            elif 'BRA ' in s:
                break
        if labels:
            hits=[n for n,s in instr if 'BRA ' in s and any('('+v+')' in s for v in labels)]
            assert len(hits)==2
            print(Path(path).name,'target(s)',*labels,'branch(es) at',*hits,'pre-CF sync',*(sync or ["none"]))
        else:
            assert "BRA " in s and "DADD " in instr[i+1][1]
            print(Path(path).name,'fallthrough after',n,s)

if __name__=='__main__':
    for p in argv[1:]:
        inspect(p)
