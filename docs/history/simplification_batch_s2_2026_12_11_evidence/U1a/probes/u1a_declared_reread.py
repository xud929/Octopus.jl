# python3 -I u1a_declared_reread.py <set probe output>... (unit U1a, 2026-12-11): the declared instances' re-reading on
# U1a's tree (u1a_set.jl's DECLARED lines, N = 400): per instance the worst distance from exact and CPU against CUDA over
# the declaration's coordinates at every turn, against its bounds; the worst per declaration and precision, and the
# census's rule (worst x 4, rounded up to a power of two) read on this tree beside the bound stated.
import sys, re, math
rows = []
for path in sys.argv[1:]:
    T = None
    label = None
    for line in open(path):
        m = re.match(r"^# (Float64|Float32):", line)
        if m:
            T = m.group(1)
        m = re.match(r"^(ok  |RED ) (.+?)\s+\d+ turns", line)
        if m:
            label = m.group(2).strip()
        m = re.match(r"^\s+DECLARED worst \(exact, CPU-CUDA\): (.*); bounds exact (\S+), CPU-CUDA (\S+) \[(.*)\]$", line)
        if m:
            per = re.findall(r"t(\d+) \(([^,]+), ([^)]+)\)", m.group(1))
            d = max(float(a) for _, a, _ in per)
            cc = max(float(b) for _, _, b in per)
            rows.append((T, m.group(4), label, d, cc, m.group(2), m.group(3)))
def pow2x4(w):
    return 2 ** math.ceil(math.log2(4 * w)) if w > 0 else 0
print("# " + " ".join(sys.argv[1:]))
print("# per declared instance: T | instance | worst d / exact bound | worst cc / CPU-CUDA bound")
for T, regime, label, d, cc, eb, cb in rows:
    print(f"{T} | {label} | d {d:.4g} / {eb} | cc {cc:.4g} / {cb} | {regime}")
print("# per declaration (the merged regime as the instance reads it) and precision: the worst, its x4 power of two")
agg = {}
for T, regime, label, d, cc, eb, cb in rows:
    for part in regime.split("; and "):
        k = (T, part)
        a = agg.setdefault(k, [0.0, 0.0, "", set()])
        if d > a[0]:
            a[0], a[2] = d, label
        a[1] = max(a[1], cc)
        a[3].add((eb, cb))
for (T, part), (d, cc, lab, bounds) in sorted(agg.items()):
    print(f"{T} | {part} | worst d {d:.4g} ({lab}) -> {pow2x4(d)} | worst cc {cc:.4g} -> {pow2x4(cc)} | stated (exact, CPU-CUDA) {sorted(bounds)}")
