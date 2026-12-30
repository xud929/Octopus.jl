"""Identify overlap in sampled GPU timings. Nonzero is a lead for manual review."""
import ast,re
from pathlib import Path
D=Path(__file__).resolve().parent
samples=0
jobs=0
clients=0
other=0
for s in (D/'placement.txt').read_text().splitlines():
    if ' start ' in s:jobs+=1
    if ' sample ' not in s:continue
    samples+=1
    app,own=s.split(' GPU ')[1].split(' ours ')
    gpu=set(map(int,ast.literal_eval(app)))
    mine=set(pid for pid,mask in ast.literal_eval(own))
    if gpu:clients+=1
    if gpu-mine:
        print('review',s[:180])
        other+=1
print('jobs',jobs,'samples',samples,'with GPU clients',clients,'other clients',other)
