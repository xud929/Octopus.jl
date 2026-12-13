# python3 -I p_summarize.py <e> <p_read output>... (unit P, 2026-12-13): the COORD lines of p_read.jl's outputs summarized
# per precision, kind (straight magnets; curved, whose x, px and z the misaligned curved element bounds), side of the
# threshold (the frame's quantum ratio q >= 2^-e, a pitch sine of 2^-(7+e): e 7 for 2^-14, 8 for 2^-15) and coordinate: the worst
# ratio d / (C_A(P) max(envX, 1)) (X's own judgement, undeclared), the worst distance from exact d (ulps of the
# coordinate's scale, either arm), the worst CPU against CUDA cc and the worst cc / (G max(envT, 1)) (G's own judgement,
# undeclared), each with the instance it was read on.
import re
import sys

E = int(sys.argv[1])
sides = {}
q_of = {}
for path in sys.argv[2:]:
    for line in open(path):
        if line.startswith("SUM "):
            m = re.match(r"SUM (\S+) \d+ (.*?) \| sine=(\S+) q=(\S+)", line)
            q_of[(m.group(1), m.group(2))] = (float(m.group(3)), float(m.group(4)))
    for line in open(path):
        if not line.startswith("COORD "):
            continue
        m = re.match(r"COORD (\S+) \d+ (.*?) \| (\S+) (.*)", line)
        T, label, c, rest = m.groups()
        kv = dict(x.split("=", 1) for x in rest.split())
        sine, q = q_of.get((T, label), (float("nan"), 0.0))
        if label.startswith("offset only"):
            side = "offset only"
        elif sine == 0 or sine != sine:
            side = "unpitched"
        else:
            side = "above" if q >= 0.75 * 2.0 ** -E else "below"   # q a power of two, printed to 4 digits
        key = (T, ("curved " if "sbend" in label else "straight ") + side, c)
        s = sides.setdefault(key, {"ratio": (0.0, ""), "d": (0.0, ""), "cc": (0.0, ""), "ccr": (0.0, ""), "n": 0})
        s["n"] += 1
        for f in ("ratio", "d", "cc", "ccr"):
            v = float(kv[f])
            if v == v and v > s[f][0]:
                s[f] = (v, label)
for key in sorted(sides):
    s = sides[key]
    print("%-7s %-16s %-2s n %3d | X ratio %7.3f (%s) | d %8.1f (%s) | cc %7.1f, G ratio %6.3f (%s)" % (
        key[0], key[1], key[2], s["n"], s["ratio"][0], s["ratio"][1], s["d"][0], s["d"][1], s["cc"][0], s["ccr"][0], s["ccr"][1]))
