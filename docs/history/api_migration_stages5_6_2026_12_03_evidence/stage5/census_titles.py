# The census's titles: every top-level testset of the suite whose body names a Machine (or a `machine`) and a
# task constructor, or calls a file-level helper that does; printed one per line.
import re, glob
out = []
for f in sorted(glob.glob('/cfs/ad/dxu/Library/Julia/Octopus/test/suite/*.jl')):
    s = open(f).read()
    starts = [(m.start(), m.group(1)) for m in re.finditer(r'^@testset\s+"((?:[^"\\]|\\.)*)"', s, re.M)]
    first = starts[0][0] if starts else len(s)
    helpers = set(m.group(1) for m in re.finditer(r'^(?:function\s+)?([A-Za-z_][A-Za-z_0-9!]*)\(.*', s[:first], re.M)
                  if re.search(r'TrackingTask|StrongStrongTask', s[m.start():m.start() + 600]))
    for i, (pos, t) in enumerate(starts):
        end = starts[i + 1][0] if i + 1 < len(starts) else len(s)
        body = s[pos:end]
        task = re.search(r'TrackingTask|StrongStrongTask', body) or any(h + '(' in body for h in helpers)
        if task and re.search(r'Machine|machine', body):
            out.append(t)
print('\n'.join(out))
