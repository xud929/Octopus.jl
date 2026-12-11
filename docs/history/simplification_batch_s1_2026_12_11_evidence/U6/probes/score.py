#!/usr/bin/env python3
# U6: score today's trigger C0 and every C3o setting (n passes, margin m, probe amplitude a, loss definition) on the
# grids probe's output (grids.jl, out/grids_*.tsv), per grid and integrator order, against three ground truths:
#   P (the note's): the probe at 1e-4 over 100 passes (R1's loss, or the kernel's with LOSS=kernel) and the class point's
#     400 particles over 100 passes. SW: the drift-kick model loses the probe or a beam particle where the twin keeps
#     both; MNW: the drift-kick model keeps both; ACC: both lose the probe, the drift-kick model before half the twin's
#     pass; IND: the rest.
#   B (beam only, independent of every probe): SW: the drift-kick model loses one of the 400 within 100 passes where the
#     twin keeps all 400; MNW: it keeps all 400; IND: both lose.
#   F (fix unit FX1's own, 2000 particles over 3 passes): SW, MNW, IND alike.
# Every truth reads the beam under the same loss definition as the probe (R1's: non-finite or ever beyond 1 m in x or y
# at a pass's end; the kernel's: non-finite).
# usage: python3 score.py out/grids_*.tsv
import sys, glob, collections, math

AMPS = ["1e-6", "1e-5", "1e-4", "1e-3"]
rows = []
for path in sys.argv[1:]:
    for line in open(path):
        if line.startswith("grid\t") or "FAILED" in line:
            continue
        f = line.rstrip("\n").split("\t")
        if len(f) < 10:
            continue
        g, order, label, route, sc, q, w0, pr, b, rb = f[:10]
        probes = [tuple(int(x) for x in p.split(",")) for p in pr.split(";")]
        beams = tuple(int(x) for x in b.split(","))
        rows.append(dict(g=g, order=int(order), label=label, route=route, scope=sc == "1", q=float(q), w0=w0 == "1",
                         pr=probes, b=beams))

def probe(r, ai, loss):  # (kd, kt) for amplitude index ai, loss "r1" or "k"
    p = r["pr"][ai]
    return (p[0], p[2]) if loss == "r1" else (p[1], p[3])

def beam(r, which, loss):  # which: 0 dk400@100, 1 tw400@100, 2 dk2000@3, 3 tw2000@3; the loss's count
    return r["b"][2 * which + (1 if loss == "r1" else 0)]

def truthP(r, loss):
    kd, kt = probe(r, 2, loss)
    bd, bt = beam(r, 0, loss), beam(r, 1, loss)
    if kd == 0 and bd == 400:
        return "MNW"
    if (kd > 0 or bd < 400) and kt == 0 and bt == 400:
        return "SW"
    if kd > 0 and kt > 0 and kd < kt / 2:
        return "ACC"
    return "IND"

def truthB(r, loss):
    bd, bt = beam(r, 0, loss), beam(r, 1, loss)
    return "MNW" if bd == 400 else ("SW" if bt == 400 else "IND")

def truthF(r, loss):
    bd, bt = beam(r, 2, loss), beam(r, 3, loss)
    return "MNW" if bd == 2000 else ("SW" if bt == 2000 else "IND")

def c3o(r, n, m, ai, loss):
    kd, kt = probe(r, ai, loss)
    return r["scope"] and 0 < kd <= n and (kt == 0 or kt >= m * kd)

def counts(rs, pred, truth):
    c = collections.Counter()
    for r in rs:
        t = truth(r)
        c[t] += 1
        if pred(r):
            c[t + "w"] += 1
    return c

def fmtc(c, with_acc=True):
    s = "SW %4d silent %4d | MNW %4d warned %4d" % (c["SW"], c["SW"] - c["SWw"], c["MNW"], c["MNWw"])
    if with_acc:
        s += " | ACC %4d warned %4d" % (c["ACC"], c["ACCw"])
    s += " | IND %4d warned %4d" % (c["IND"], c["INDw"])
    return s

groups = collections.OrderedDict()
for key in [("G1", 4), ("G2", 4), ("G3", 4), ("FX1a", 4), ("FX1b", 4), ("FX1a", 2), ("FX1b", 2)]:
    groups[key] = [r for r in rows if (r["g"], r["order"]) == key]
print("instances per (grid, order):", {"%s/o%d" % k: len(v) for k, v in groups.items()})

settings = [("C0 q > 0.25 (today; order 4 only)", lambda r: r["w0"])]
for n in (10, 20, 30, 50):
    for m in (1.5, 2, 3):
        settings.append(("C3o n=%d m=%g a=1e-4" % (n, m), (lambda n, m: lambda r, loss: c3o(r, n, m, 2, loss))(n, m)))
for ai, a in enumerate(AMPS):
    if ai == 2:
        continue
    settings.append(("C3o n=30 m=2 a=%s" % a, (lambda ai: lambda r, loss: c3o(r, 30, 2, ai, loss))(ai)))

for loss in ("r1", "k"):
    print("\n==================== loss definition: %s ====================" % ("R1's (non-finite or |x|,|y| > 1 m)" if loss == "r1" else "the kernel's (non-finite)"))
    for (g, order), rs in groups.items():
        print("\n-- %s, integrator order %d, %d instances" % (g, order, len(rs)))
        for tname, truth in (("P", lambda r: truthP(r, loss)), ("B", lambda r: truthB(r, loss)), ("F", lambda r: truthF(r, loss))):
            for name, pred in settings:
                p = pred if name.startswith("C0") else (lambda pred: lambda r: pred(r, loss))(pred)
                if tname != "P" and not (name.startswith("C0") or name.startswith("C3o n=30 m=2") or name.startswith("C3o n=10 m=2")
                                         or name.startswith("C3o n=30 m=1.5")):
                    continue
                print("  truth %s  %-34s %s" % (tname, name, fmtc(counts(rs, p, truth), tname == "P")))

# the chosen setting's disagreements, listed (truth P, R1's loss)
def listing(n, m, ai, loss):
    print("\n==== C3o n=%d m=%g a=%s loss %s: every SW left silent, every MNW or IND warned (truth P) ====" % (n, m, AMPS[ai], loss))
    for (g, order), rs in groups.items():
        for r in rs:
            t = truthP(r, loss)
            w = c3o(r, n, m, ai, loss)
            if (t == "SW" and not w) or (t in ("MNW", "IND") and w):
                print("  %s o%d %-44s %-3s warned %-5s probe(dk, twin) %s beam400 %s/%s beam2000@3 %s/%s q %.3g" % (
                    g, order, r["label"], t, w, probe(r, ai, loss), beam(r, 0, loss), beam(r, 1, loss), beam(r, 2, loss), beam(r, 3, loss), r["q"]))
listing(30, 2, 2, "r1")
listing(30, 2, 2, "k")

# order 2: the silent losses (the warning's scope is order 4; question 5)
print("\n==== order 2: SW instances under truth P (R1's loss) and truth B, and how many C3o n=30 m=2 a=1e-4 would catch ====")
for g in ("FX1a", "FX1b"):
    rs = groups[(g, 2)]
    swp = [r for r in rs if truthP(r, "r1") == "SW"]
    swb = [r for r in rs if truthB(r, "r1") == "SW"]
    swf = [r for r in rs if truthF(r, "r1") == "SW"]
    print("  %s order 2: SW(P) %d (C3o catches %d), SW(B) %d (C3o catches %d), SW(F, 3 passes) %d (C3o catches %d)" % (
        g, len(swp), sum(c3o(r, 30, 2, 2, "r1") for r in swp), len(swb), sum(c3o(r, 30, 2, 2, "r1") for r in swb),
        len(swf), sum(c3o(r, 30, 2, 2, "r1") for r in swf)))
    for r in swp[:400]:
        print("     %s %-44s probe(dk, twin) %s beam400 %s/%s beam2000@3 %s/%s C3o %s" % (
            g, r["label"], probe(r, 2, "r1"), beam(r, 0, "r1"), beam(r, 1, "r1"), beam(r, 2, "r1"), beam(r, 3, "r1"), c3o(r, 30, 2, 2, "r1")))
