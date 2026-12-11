import sys, math, struct
base = [l.rstrip("\n").split("\t") for l in open(sys.argv[1])]
new = [l.rstrip("\n").split("\t") for l in open(sys.argv[2])]
assert len(base) == len(new)
def ulpdist(a, b, T):
    if T == "Float32":
        fa = struct.unpack("<i", struct.pack("<f", a))[0]; fb = struct.unpack("<i", struct.pack("<f", b))[0]
    else:
        fa = struct.unpack("<q", struct.pack("<d", a))[0]; fb = struct.unpack("<q", struct.pack("<d", b))[0]
    if fa < 0: fa = -(fa & 0x7fffffffffffffff) if T != "Float32" else -(fa & 0x7fffffff)
    if fb < 0: fb = -(fb & 0x7fffffffffffffff) if T != "Float32" else -(fb & 0x7fffffff)
    return abs(fa - fb)
def num(s):
    s = s.replace("f0", "").replace("Inf32", "inf").replace("NaN32", "nan").replace("Inf", "inf").replace("NaN", "nan")
    if "f" in s and "e" not in s:
        pass
    s = s.replace("f", "e")
    return float(s)
stats = {}
bigdiff = []
lossdiff = []
for b, n in zip(base, new):
    assert b[:3] == n[:3], (b[:3], n[:3])
    label, T, ip = b[:3]
    if ip == "ERR":
        if b != n: print("ERR differs", label, T, b[3:], n[3:])
        continue
    if T == "BigFloat":
        if b[3:] != n[3:]:
            bigdiff.append((label, ip, [(i, x, y) for i, (x, y) in enumerate(zip(b[3:], n[3:])) if x != y]))
        continue
    vb = [num(x) for x in b[3:]]; vn = [num(x) for x in n[3:]]
    nb = [math.isnan(x) for x in vb]; nn = [math.isnan(x) for x in vn]
    if nb != nn:
        lossdiff.append((label, T, ip, b[3:], n[3:]))
        continue
    mx = 0
    for x, y in zip(vb, vn):
        if math.isnan(x): continue
        mx = max(mx, ulpdist(x, y, T))
    key = (label, T)
    stats[key] = max(stats.get(key, 0), mx)
print("BigFloat outputs differing (should be none):", len(bigdiff))
for d in bigdiff[:20]: print("  ", d[0], "particle", d[1], [(i, x[:30], y[:30]) for i, x, y in d[2]][:3])
print("NaN (loss) pattern differing:", len(lossdiff))
for d in lossdiff[:20]: print("  ", d)
print("max ulp distance new vs base per instance (3 passes, raw coordinate ulps):")
for k, v in stats.items(): print("  %-45s %-8s %d" % (k[0], k[1], v))
