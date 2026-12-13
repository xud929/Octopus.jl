#!/usr/bin/env python3
# s_solenoid_summary.py (unit S, 2026-12-13): the solenoid scan's outputs (s_solenoid_scan.jl, under the bulk directory:
# 182 instances per precision, about 600 kB) reduced to what the decision reads: each file's header lines, the table of
# the largest ratio d / (C_A(P) max(envX, 1)) per magnet and rotation angle per step (`!` a B on a coordinate no
# declaration bounds or a declared bound exceeded, `d` declared and within its bounds), every SUM line, and the largest
# CPU-against-CUDA reading (cc, ulps of each coordinate's scale) of the plain and the multipole solenoids.
# Usage: python3 -I s_solenoid_summary.py <scan output files...>
import collections, re, sys

files = sys.argv[1:]
heads, sums, cc = [], [], collections.defaultdict(float)
for f in files:
    for line in open(f):
        line = line.rstrip('\n')
        if line.startswith('# '):
            heads.append(line)
        elif line.startswith('SUM '):
            sums.append(line)
        elif line.startswith('COORD '):
            m = re.search(r' cc=([0-9.eE+-]+|NaN)', line)
            if m and m.group(1) != 'NaN':
                kind = 'plain' if ' plain ' in line else 'multipole'
                T = line.split()[1]
                cc[(kind, T)] = max(cc[(kind, T)], float(m.group(1)))
table, angles = collections.defaultdict(dict), set()
for line in sums:
    m = re.match(r'SUM (\w+) 2000 (.*) ANGLE ([0-9.]+) \| maxratio=([0-9.]+) undeclaredB=(\S+) overbound=(.*) declared=(.*)', line)
    T, lab, a, r, u, o, d = m.groups()
    a = float(a)
    angles.add(a)
    table[(lab, T)][a] = (float(r), u != 'none', o.strip() != 'none', d.strip() != 'none')
angles = sorted(angles)
for h in heads:
    print(h)
print('# the table: the largest ratio over x, px, y, py, z, pz and turns 1 to 3, either arm; ! B undeclared or over its'
      ' declared bound, d declared within its bounds, . not scanned')
print('%-40s %-8s' % ('magnet', 'T') + ''.join('%7s' % a for a in angles))
for k in sorted(table):
    row = ''
    for a in angles:
        if a in table[k]:
            r, u, o, d = table[k][a]
            row += '%6.2f%s' % (r, '!' if (u or o) else ('d' if d else ' '))
        else:
            row += '      .'
    print('%-40s %-8s' % k + row)
print('# the largest CPU-against-CUDA reading (ulps of the coordinate\'s scale):',
      ', '.join('%s %s %.4g' % (k[0], k[1], v) for k, v in sorted(cc.items())))
print('# every SUM line')
for line in sorted(sums):
    print(line)
