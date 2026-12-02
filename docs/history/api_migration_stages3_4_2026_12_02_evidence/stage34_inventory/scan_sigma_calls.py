# Multi-line head scan of the live tree for Beam / LumpedRadSpec calls passing `sigma`, qualified
# heads (`Octopus.`) included. Reviewer scratch for the stage-3 review (2026-12-02); Python 3 only.
import re, os
from collections import Counter
root = os.environ.get("OCTOPUS_ROOT", "/cfs/ad/dxu/Library/Julia/Octopus")
head = re.compile(r'(?<![A-Za-z0-9_.])((?:Octopus\.)?(?:Beam|LumpedRadSpec)(?:\{[^}]*\})?)\(')
sig = re.compile(r'(?<![A-Za-z0-9_])sigma\s*=(?!=)')
rows = []
for d in ['src', 'ext', 'test', 'validation', 'profiling', 'examples', 'docs']:
    for dp, _, fs in os.walk(os.path.join(root, d)):
        if 'docs/history' in dp:
            continue
        for f in fs:
            if not (f.endswith('.jl') or f.endswith('.md')):
                continue
            p = os.path.join(dp, f)
            txt = open(p, encoding='utf-8', errors='replace').read()
            for m in head.finditer(txt):
                i, depth = m.end(), 1
                while i < len(txt) and depth > 0:
                    depth += (txt[i] == '(') - (txt[i] == ')')
                    i += 1
                if sig.search(txt[m.end():i - 1]):
                    rows.append((os.path.relpath(p, root), txt.count('\n', 0, m.start()) + 1, m.group(1)))
for k, v in sorted(Counter(r[0] for r in rows).items(), key=lambda x: -x[1]):
    print(f"{v:4d} {k}")
print("TOTAL", len(rows))
print("--- qualified heads ---")
for r in rows:
    if r[2].startswith('Octopus.'):
        print(r)
