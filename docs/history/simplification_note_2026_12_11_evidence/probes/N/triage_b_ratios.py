# Author N, the simplification note (2026-12-11), section 4.1: from the rounding triage's TSV of 2026-12-08 (tree
# 26f55db; docs/history/rounding_triage_2026_12_08_evidence/rounding_triage.tsv.gz), the generic rule's ratio per
# coordinate, CPU against CUDA over max(envT, 1), the largest over the coordinates, for every row the triage classed B
# (and, for comparison, A) at each turn count it measured (1, the class's 3, 10, 100; 20 for case L), and per B family.
# Run from the repository root:
#   python3 -I /tmp/claude-octopus-sn/N/probes/triage_b_ratios.py > /tmp/claude-octopus-sn/N/probes/triage_b_ratios.out
import gzip, collections, math, re
TSV = "docs/history/rounding_triage_2026_12_08_evidence/rounding_triage.tsv.gz"
C = ('x', 'px', 'y', 'py', 'z', 'pz')
rows = collections.defaultdict(dict)
cat = {}
with gzip.open(TSV, 'rt') as f:
    hdr = f.readline().rstrip('\n').split('\t')
    for line in f:
        d = dict(zip(hdr, line.rstrip('\n').split('\t')))
        def val(c):
            try:
                return float(d[c])
            except ValueError:
                return float('nan')
        rows[(d['label'], d['precision'], int(d['turns']))][d['quantity']] = [val(c) for c in C]
        cat[(d['label'], d['precision'])] = d['category']
def pair(q):
    cc = q.get('cpu_cuda_ulps') if 'cpu_cuda_ulps' in q else q.get('series_cpu_cuda_ulps')
    env = q.get('envT_ulps') if 'envT_ulps' in q else q.get('series_envT_ulps')
    return cc, env
def worst(cc, env):
    best = (0.0, None, None, None)
    for i, (a, e) in enumerate(zip(cc, env)):
        if math.isnan(a) or math.isnan(e):
            continue
        r = a / max(e, 1.0)
        if r > best[0]:
            best = (r, C[i], a, e)
    return best
for which in ('B', 'A'):
    print(f"== category {which}: per coordinate CPU-CUDA / max(envT,1), by turn count, the largest 6 each")
    by_t = collections.defaultdict(list)
    for (label, T, t), q in rows.items():
        if not cat.get((label, T), '').startswith(which):
            continue
        cc, env = pair(q)
        if cc is None or env is None:
            continue
        b = worst(cc, env)
        if b[1] is not None:
            by_t[t].append((b[0], label, T, b[1], b[2], b[3]))
    for t in sorted(by_t):
        L = sorted(by_t[t], reverse=True)
        print(f"  turns {t}: {len(L)} points, {sum(1 for x in L if x[0] > 32)} beyond 32x")
        for x in L[:6]:
            print(f"     {x[0]:8.2f}  {x[1]} [{x[2]}] {x[3]}: cc {x[4]:.4g} envT {x[5]:.4g}")
groups = {
    'quarter/half turn': r'quarter turn|half-turn edge', 'pitched': r'pitch',
    'translations 1 cm': r'(x_offset 1 cm|offsets 1 cm|beyond the 0.01 m edge)',
    'solenoid pi': r'solenoid (at|beyond) the 3.14', 'damping in maps': r'radiation damping in maps',
    'tilted face': r'tilt 0.3', 'case L': r'case L', 'lenses': r'thin lens'}
print("== B families: the largest ratio per turn count")
for g, pat in groups.items():
    best = collections.defaultdict(float)
    for (label, T, t), q in rows.items():
        if not cat.get((label, T), '').startswith('B') or not re.search(pat, label):
            continue
        cc, env = pair(q)
        if cc is None or env is None:
            continue
        best[t] = max(best[t], worst(cc, env)[0])
    print(f"  {g:22s} " + "  ".join(f"t{t}: {best[t]:.3g}" for t in sorted(best)))
