"""Read a four-thread Pkg.test hidden checkpoint, print its accounting and omitted rows."""
import hashlib
import re
import sys
from pathlib import Path
p=Path(sys.argv[1])
raw=p.read_bytes()
data=raw.decode()
s=data.split('=== PARALLEL GATE SUMMARY: ')
assert len(s)==2 and "exactly-once violations: 0" in s[1] and "Testing Octopus tests passed" in s[1]
assert 'NO CUDA DEVICE' in data
print('CUDA_VISIBLE_DEVICES= (empty)')
print('Log SHA-256',hashlib.sha256(raw).hexdigest())
counts=re.findall(r'(?m)^  (\w+\.jl)\s+ok\s+[\d.]+ min\s+(\d+)\s+0\s+0\s+(\d+)\s+0\s+0\s+(\d+)',s[1])
assert len(counts)==int(s[1].split()[0])
print('Done, passed assertions, skipped or broken',*[sum(int(c[i]) for c in counts) for i in [1,2,3]])
print('=== PARALLEL GATE SUMMARY: '+s[1].strip())
print('\nSkipped or broken checks')
lines=s[0].splitlines()
for i,line in enumerate(lines):
    if line.startswith("Test Summary:") and "Broken" in line:
        print(line.strip(),lines[i+1].strip(),sep='\n')
for line in lines:
    if line.startswith(('    MPI seam','    MPI PIC contract','The multi-process seam runs','Programmed ring','T12 q=')):
        print(line)
