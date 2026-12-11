# Compare accuracy_base.tsv and accuracy_new.tsv (plan step 9d unit SD): per instance, precision and arm, the
# worst coordinate's ulps of scale from the 256-bit result, before and after, and any coordinate that got worse
# by more than max(1 ulp, 25 %).
import sys, csv, math
def load(p):
    d = {}
    for r in csv.DictReader(open(p), delimiter='\t'):
        d[(r['instance'], r['T'], r['arm'])] = (r['bodies'], [float(r[c]) for c in ('x', 'px', 'y', 'py', 'z', 'pz')])
    return d
a, b = load(sys.argv[1]), load(sys.argv[2])
names = ('x', 'px', 'y', 'py', 'z', 'pz')
worse, better, same = [], [], 0
rows = []
for k in sorted(set(a) & set(b)):
    ua, ub = a[k][1], b[k][1]
    wa = max(v for v in ua if not math.isnan(v)) if any(not math.isnan(v) for v in ua) else float('nan')
    wb = max(v for v in ub if not math.isnan(v)) if any(not math.isnan(v) for v in ub) else float('nan')
    rows.append((k, b[k][0], wa, wb))
    for i, (x, y) in enumerate(zip(ua, ub)):
        if math.isnan(x) or math.isnan(y):
            continue
        if y > x + max(1.0, 0.25 * x):
            worse.append((k, names[i], x, y))
        elif x > y + max(1.0, 0.25 * y):
            better.append((k, names[i], x, y))
print("instances x precision x arm compared:", len(rows), " only in base:", len(set(a) - set(b)), " only in new:", len(set(b) - set(a)))
print("coordinates WORSE by more than max(1 ulp, 25%):", len(worse))
for w in worse:
    print("  WORSE", w)
print("coordinates BETTER by more than max(1 ulp, 25%):", len(better))
for w in sorted(better, key=lambda t: -(t[2] - t[3]))[:60]:
    print("  BETTER", w)
print("\nworst coordinate per row (base -> new):")
for k, bod, wa, wb in rows:
    print("  %-70s %-8s %-5s %-12s %10.4g -> %-10.4g" % (k[0][:70], k[1], k[2], bod[:12], wa, wb))
