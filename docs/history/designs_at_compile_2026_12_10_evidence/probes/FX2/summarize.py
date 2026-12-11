import re, collections
lines = open('/tmp/claude-octopus-s9d/FX2/out/costs_final_clean.txt').read().splitlines()
tree = None
vals = collections.defaultdict(lambda: collections.defaultdict(list))
for l in lines:
    m = re.match(r'== (\w+) tree (\S+) rep', l)
    if m:
        tree = m.group(2).replace('wt-', ''); continue
    m = re.match(r'RECOMPILE (\w+) min ([\d.e-]+) .*allocated (\d+)', l)
    if m: vals['recompile ' + m.group(1) + ' (ms)'][tree].append(float(m.group(2)) * 1e3); vals['recompile ' + m.group(1) + ' alloc MB'][tree].append(int(m.group(3)) / 1e6); continue
    m = re.match(r'COMPILE arc (\w+) (\w+) warm min ([\d.e-]+)', l)
    if m: vals['warm arc compile %s %s (ms)' % (m.group(1), m.group(2))][tree].append(float(m.group(3)) * 1e3); continue
    m = re.match(r'DUAL cell objective: plain ([\d.e-]+) s, gradient ([\d.e-]+) s, hessian ([\d.e-]+)', l)
    if m:
        for k, v in zip(('plain', 'gradient', 'hessian'), m.groups()): vals['R1 cell, repeated point: %s (ms)' % k][tree].append(float(v) * 1e3)
        continue
    m = re.match(r"FRESH RECOMPILE \(bends' knob\) (\w+)\s+min ([\d.]+)", l)
    if m: vals["recompile, bends' knob moved %s (ms)" % m.group(1)][tree].append(float(m.group(2)) * 1e3); continue
    m = re.match(r'FRESH DUAL cell (\w+)\s*: plain ([\d.]+) s, gradient ([\d.]+) s, hessian ([\d.]+) s \(gradient at a repeated point ([\d.]+)', l)
    if m:
        for k, v in zip(('plain', 'gradient', 'hessian', 'gradient repeated'), m.groups()[1:]):
            vals['cell %s fresh point: %s (ms)' % (m.group(1), k)][tree].append(float(v) * 1e3)
        continue
    m = re.match(r'BEND (\w+)\s+(\w+)\s+order (\d) (\S+)\s+compile same\s+([\d.]+) us, fresh\s+([\d.]+)', l)
    if m:
        k = 'bend %s %s o%s %s' % m.groups()[:4]
        vals[k + ' same (us)'][tree].append(float(m.group(5))); vals[k + ' fresh (us)'][tree].append(float(m.group(6))); continue
    m = re.match(r'DUALBEND (\w+)\s+order (\d) compile dual\s+([\d.]+) us, nested\s+([\d.]+)', l)
    if m:
        vals['dual bend %s o%s fresh (us)' % m.groups()[:2]][tree].append(float(m.group(3)))
        vals['nested dual bend %s o%s fresh (us)' % m.groups()[:2]][tree].append(float(m.group(4))); continue
    m = re.match(r'(.{34}) (\w+)\s+same\s+([\d.]+) us\s+fresh\s+([\d.]+)', l)
    if m:
        k = m.group(1).strip() + ' ' + m.group(2)
        vals[k + ' same (us)'][tree].append(float(m.group(3))); vals[k + ' fresh (us)'][tree].append(float(m.group(4))); continue
trees = ['53aa7dc', '2f4c92c', 'fx2a']
print('%-58s %10s %10s %10s' % ('quantity (min of 2 ABAB reps, pinned 20-23)', '53aa7dc', '2f4c92c', 'FX2'))
for k, d in vals.items():
    print('%-58s %10s %10s %10s' % (k, *[('%.3g' % min(d[t])) if d[t] else '-' for t in trees]))
