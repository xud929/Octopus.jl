# Per-turn ratios from an ABAB cost log (plan step 9d unit SD): for each configuration, base and new median of
# the per-run minimum per-turn times, and new/base per pair with [min, max] over pairs.
import sys, re, statistics
cur = None
runs = {}
for line in open(sys.argv[1]):
    m = re.match(r'PAIR (\d+) (base|new) (.*)', line.strip())
    if m:
        cur = (int(m.group(1)), m.group(2), m.group(3)); continue
    m = re.match(r'RESULT .* per-turn min (\S+) median', line)
    if m and cur:
        runs[cur] = float(m.group(1))
cfgs = sorted({k[2] for k in runs}, key=lambda c: c)
print("| configuration | base s/turn (median of pairs) | new s/turn | new/base median [min, max] over pairs | pairs |")
print("|---|---|---|---|---|")
for c in cfgs:
    pairs = sorted({k[0] for k in runs if k[2] == c})
    r = [(runs[(p, 'base', c)], runs[(p, 'new', c)]) for p in pairs if (p, 'base', c) in runs and (p, 'new', c) in runs]
    if not r:
        continue
    ratios = [n / b for b, n in r]
    print("| %s | %.5g | %.5g | %.3f [%.3f, %.3f] | %d |" % (c, statistics.median(b for b, _ in r), statistics.median(n for _, n in r),
                                                          statistics.median(ratios), min(ratios), max(ratios), len(r)))
