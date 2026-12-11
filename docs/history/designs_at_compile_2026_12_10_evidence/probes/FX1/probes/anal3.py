from anal2 import *
import sys
o = int(sys.argv[1]); M = float(sys.argv[2])
rs = loadm(o)
ins = lambda r: r['q'] <= 0.25 and r['sf'] <= 1.0 and r['angle'] <= 1.2 and abs(1 - r['kfac']) <= M * (1 + 1e-9)
print('ORDER', o, 'mismatch <=', M)
for a in sorted(set(r['angle'] for r in rs)):
    s = [r for r in rs if ins(r) and r['angle'] == a and r['k1'] != 0]
    if not s:
        continue
    m64 = max(s, key=lambda r: r['w64']); m32 = max(s, key=lambda r: r['w32'])
    print('  angle %-5s n=%3d grad w64 %8.1f (%s)  w32 %8.1f (%s)' % (a, len(s), m64['w64'], fmt(m64)[:34], m32['w32'], fmt(m32)[:34]))
s = [r for r in rs if ins(r) and r['k1'] == 0]
print('  pure dipoles: by turn/step')
for lo, hi in ((0, 0.01), (0.01, 0.03), (0.03, 0.05), (0.05, 0.07), (0.07, 0.1), (0.1, 0.2), (0.2, 1)):
    t = [r for r in s if lo <= r['ts'] < hi]
    if t:
        m = max(t, key=lambda r: max(r['w64'], r['w32']))
        print('   ts[%s,%s) n=%d %s %s  at %s' % (lo, hi, len(t), max(r['w64'] for r in t), max(r['w32'] for r in t), fmt(m)[:40]))
