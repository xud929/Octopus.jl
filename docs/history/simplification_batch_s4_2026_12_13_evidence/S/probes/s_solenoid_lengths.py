#!/usr/bin/env python3
# s_solenoid_lengths.py (unit S, 2026-12-13; lead RV3-17): from s_solenoid_scan.jl's outputs (scans nst1band,
# plainedge, nearpi, lengths), inside the pi band (0.13 rad below to 0.16 above pi per step), (1) per precision, kind
# (plain, or a quadrupole at nst 1) and length, the worst px / py reading (ulps of their scale, either arm, turns 1 to 3)
# beside |ks| at pi (2 a / L plain, 4 a / L at nst 1, the half step): the reading follows |ks|, not L; (2) the worst per
# |ks| tier (up to 8.5, 8.5 to 140, above 140) and the census's rule (x 4 to a power of 2).
# Usage: python3 -I s_solenoid_lengths.py <scan outputs...>
import collections, math, re, sys

lo, hi = math.pi - 0.13, math.pi + 0.16
per, tier, other = collections.defaultdict(float), collections.defaultdict(lambda: (0.0, '')), collections.defaultdict(float)
for f in sys.argv[1:]:
    for line in open(f):
        m = re.match(r'COORD (\w+) 2000 solenoid L ([0-9.]+) (.*?)ANGLE ([0-9.e-]+) \| (\w+) d=(\S+) at=(\d+) ratio=(\S+)', line)
        if not m:
            continue
        T, L, kind, a, c, d, at, r = m.groups()
        L, a, d, r = float(L), float(a), float(d), float(r)
        if not (lo <= a <= hi) or ('nst' in kind and 'nst 1 ' not in kind):
            continue
        nst1 = 'nst 1 ' in kind
        ks = (4 if nst1 else 2) * a / L
        t = 'up to 8.5' if ks <= 8.5 else ('8.5 to 140' if ks <= 140 else 'above 140')
        if c in ('px', 'py'):
            k = (T, 'nst 1 ' + kind.split('kn')[-1].strip() if nst1 else 'plain', L)
            per[k] = max(per[k], d)
            if d > tier[(T, t)][0]:
                tier[(T, t)] = (d, 'L %g %s a %.4f |ks| %.1f' % (L, kind.strip(), a, ks))
        else:
            other[(T, t)] = max(other[(T, t)], r)
print('(1) worst px / py inside the band, per kind and length, with |ks| at pi')
for k in sorted(per):
    T, kind, L = k
    ks = (4 if kind != 'plain' else 2) * math.pi / L
    print('  %-8s %-22s L %5.2f |ks| at pi %7.1f  worst %7.0f' % (T, kind, L, ks, per[k]))
print('(2) per |ks| tier: the worst px / py, the rule (x 4 to a power of 2), the largest X ratio on the other coordinates')
for k in sorted(tier):
    d, w = tier[k]
    print('  %-8s |ks| %-11s worst %6.0f (%s) rule %6d; x, y, z at most %.2f of X' % (k[0], k[1], d, w, 2 ** math.ceil(math.log2(4 * d)), other[k]))
