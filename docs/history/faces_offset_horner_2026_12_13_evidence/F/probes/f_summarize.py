# python3 -I f_summarize.py <f_read output>... (unit F, the faces' offset session, 2026-12-13; after unit P's
# p_summarize.py): the COORD lines of f_read.jl's outputs summarized per precision, family (straight magnets to 3 m,
# long straight magnets of 6 to 30 m, curved bodies, misaligned beam lines, the set's rows), side of the threshold (the
# frame's quantum ratio q >= 2^-8, a pitch sine of 2^-15; "unpitched" for an offset or roll alone) and coordinate: the
# worst ratio d / (C_A(P) max(envX, 1)) (X's own judgement, undeclared), the worst distance from exact d (ulps of the
# coordinate's scale, either arm), the worst CPU against CUDA cc and the worst cc / (G max(envT, 1)), each with the
# instance it was read on; and the instances that THREW or read RED (the tree's declarations).
import re
import sys

E = 8
sides = {}
q_of = {}
bad = []
for path in sys.argv[1:]:
    for line in open(path):
        if line.startswith("SUM "):
            m = re.match(r"SUM (\S+) \d+ (.*?) \| sine=(\S+) q=(\S+)", line)
            q_of[(m.group(1), m.group(2))] = (float(m.group(3)), float(m.group(4)))
        elif line.startswith("THREW") or line.startswith("RED "):
            bad.append(line.rstrip()[:240])
    for line in open(path):
        if not line.startswith("COORD "):
            continue
        m = re.match(r"COORD (\S+) \d+ (.*?) \| (\S+) (.*)", line)
        T, label, c, rest = m.groups()
        kv = dict(x.split("=", 1) for x in rest.split())
        sine, q = q_of.get((T, label), (float("nan"), 0.0))
        if sine == 0 or sine != sine:
            side = "unpitched"
        else:
            side = "above" if q >= 0.75 * 2.0 ** -E else "below"
        if label.startswith("set: "):
            fam = "set"
        elif label.startswith("bmad ") or label.startswith("madx "):
            fam = "line"
        elif "sbend" in label:
            fam = "curved"
        elif re.search(r" L (6|10|20|30) ", label):
            fam = "long"
        else:
            fam = "straight"
        key = (T, fam + " " + side, c)
        s = sides.setdefault(key, {"ratio": (0.0, ""), "d": (0.0, ""), "cc": (0.0, ""), "ccr": (0.0, ""), "n": 0})
        s["n"] += 1
        for f in ("ratio", "d", "cc", "ccr"):
            v = float(kv[f])
            if v == v and v > s[f][0]:
                s[f] = (v, label)
for key in sorted(sides):
    s = sides[key]
    print("%-7s %-18s %-2s n %3d | X ratio %7.3f (%s) | d %8.1f (%s) | cc %7.1f, G ratio %6.3f (%s)" % (
        key[0], key[1], key[2], s["n"], s["ratio"][0], s["ratio"][1], s["d"][0], s["d"][1], s["cc"][0], s["ccr"][0], s["ccr"][1]))
print("# THREW or RED (the tree's declarations): %d" % len(bad))
for b in bad:
    print(b)
