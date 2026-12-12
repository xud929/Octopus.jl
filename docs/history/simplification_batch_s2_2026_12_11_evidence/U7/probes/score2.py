#!/usr/bin/env python3
# U7 (2026-12-11): score C3o at integrator ORDER 2 on the order-2 grids probe's output (grids.jl, base tree 7931719),
# unit U6's truths and settings unchanged (U6's score.py, read for order 2):
#   P: the probe at 1e-4 over 100 passes (R1's loss, or the kernel's) and the class point's 400 particles over 100
#      passes. SW: the drift-kick model loses the probe or a beam particle where the twin keeps both; MNW: it keeps
#      both; ACC: both lose the probe, the drift-kick model before half the twin's pass; IND: the rest.
#   B: beam only (400 particles, 100 passes). F: 2000 particles over 3 passes.
# Added by U7: per grid the implementation's own verdict (the impl column: `_dk_survival_verdict` on the base, called on
# the order-2 magnet directly) against the harness's C3o (n 30, margin 2, amplitude 1e-4, R1's loss), and the remedies
# it names.
# usage: python3 score2.py <bulk>/grids/grids_*.tsv
import sys, collections

AMPS = ["1e-6", "1e-5", "1e-4", "1e-3"]
rows = []
bad = collections.Counter()
for path in sys.argv[1:]:
    for line in open(path):
        if line.startswith("grid\t"):
            continue
        f = line.rstrip("\n").split("\t")
        if len(f) < 11:
            bad[f[3] if len(f) > 3 else "short"] += 1
            continue
        g, order, label, route, sc, q, w0, pr, b, rb, iv = f[:11]
        probes = [tuple(int(x) for x in p.split(",")) for p in pr.split(";")]
        beams = tuple(int(x) for x in b.split(","))
        ivf = iv.split(",")
        rows.append(dict(g=g, order=int(order), label=label, route=route, scope=sc == "1", pr=probes, b=beams, rb=rb,
                         iscope=ivf[0] == "1", iwarn=ivf[1] == "1", ilost=int(ivf[2]), itwin=int(ivf[3]), ineed=ivf[4]))
print("rows read:", len(rows), "; not measured:", dict(bad))

def probe(r, ai, loss):
    p = r["pr"][ai]
    return (p[0], p[2]) if loss == "r1" else (p[1], p[3])

def beam(r, which, loss):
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

GROUPS = ["G1o2", "G2o2", "G3o2", "FX1a", "FX1b", "IG2a", "IG2b"]
groups = collections.OrderedDict((g, [r for r in rows if r["g"] == g]) for g in GROUPS)
print("instances per grid (all order 2):", {g: len(v) for g, v in groups.items()})
print("routes per grid:", {g: dict(collections.Counter(r["route"] for r in v)) for g, v in groups.items()})
print("twin rebuilt from the magnet bitwise the spec twin's (probe, one pass, and route):",
      {g: dict(collections.Counter(r["rb"] for r in v)) for g, v in groups.items()})

settings = []
for n in (10, 20, 30, 50):
    for m in (1.5, 2, 3):
        settings.append(("C3o n=%d m=%g a=1e-4" % (n, m), (lambda n, m: lambda r, loss: c3o(r, n, m, 2, loss))(n, m)))
for ai, a in enumerate(AMPS):
    if ai == 2:
        continue
    settings.append(("C3o n=30 m=2 a=%s" % a, (lambda ai: lambda r, loss: c3o(r, 30, 2, ai, loss))(ai)))

for loss in ("r1", "k"):
    print("\n==================== loss definition: %s ====================" % ("R1's (non-finite or |x|,|y| > 1 m)" if loss == "r1" else "the kernel's (non-finite)"))
    for g, rs in groups.items():
        print("\n-- %s, integrator order 2, %d instances" % (g, len(rs)))
        for tname, truth in (("P", lambda r: truthP(r, loss)), ("B", lambda r: truthB(r, loss)), ("F", lambda r: truthF(r, loss))):
            for name, pred in settings:
                if tname != "P" and not (name.startswith("C3o n=30 m=2 ") or name.startswith("C3o n=10 m=2 ")
                                         or name.startswith("C3o n=30 m=1.5")):
                    continue
                p = (lambda pred: lambda r: pred(r, loss))(pred)
                print("  truth %s  %-24s %s" % (tname, name, fmtc(counts(rs, p, truth), tname == "P")))

def listing(n, m, ai, loss):
    print("\n==== C3o n=%d m=%g a=%s loss %s: every SW left silent, every MNW or IND warned (truth P) ====" % (n, m, AMPS[ai], loss))
    for g, rs in groups.items():
        for r in rs:
            t = truthP(r, loss)
            w = c3o(r, n, m, ai, loss)
            if (t == "SW" and not w) or (t in ("MNW", "IND") and w):
                print("  %s %-48s %-3s warned %-5s probe(dk, twin) %s beam400 %s/%s beam2000@3 %s/%s" % (
                    g, r["label"], t, w, probe(r, ai, loss), beam(r, 0, loss), beam(r, 1, loss), beam(r, 2, loss), beam(r, 3, loss)))
listing(30, 2, 2, "r1")

# the implementation's verdict (order-generic on the base) against the harness's C3o
print("\n==== the implementation's verdict (_dk_survival_verdict, called on the order-2 magnet) against the harness's C3o n=30 m=2 a=1e-4 R1 ====")
for g, rs in groups.items():
    agree = sum(1 for r in rs if r["iwarn"] == c3o(r, 30, 2, 2, "r1"))
    scope = sum(1 for r in rs if r["iscope"] == r["scope"])
    lost = sum(1 for r in rs if (not r["iwarn"]) or r["ilost"] == probe(r, 2, "r1")[0])
    warned = [r for r in rs if r["iwarn"]]
    need = collections.Counter(r["ineed"] for r in warned)
    print("  %s: verdict agrees %d of %d, scope agrees %d of %d, lost pass agrees on %d of %d; warned %d; remedy nst named %s" % (
        g, agree, len(rs), scope, len(rs), lost, len(rs), len(warned), dict(sorted(need.items(), key=lambda kv: (kv[0] == "-", int(kv[0]) if kv[0] != "-" else 0)))))
    for r in rs:
        if r["iwarn"] != c3o(r, 30, 2, 2, "r1"):
            print("     DISAGREE %s %s impl %s harness probe %s" % (g, r["label"], (r["iwarn"], r["ilost"], r["itwin"]), probe(r, 2, "r1")))

# the order-2 silent losses U6 listed (FX1a/FX1b, truth P, R1's loss): how many the chosen setting catches, per band
print("\n==== order 2: SW instances under truth P (R1's loss), truth B and F, and how many C3o n=30 m=2 a=1e-4 catches ====")
for g, rs in groups.items():
    swp = [r for r in rs if truthP(r, "r1") == "SW"]
    swb = [r for r in rs if truthB(r, "r1") == "SW"]
    swf = [r for r in rs if truthF(r, "r1") == "SW"]
    print("  %s: SW(P) %d (C3o catches %d), SW(B) %d (catches %d), SW(F, 3 passes) %d (catches %d)" % (
        g, len(swp), sum(c3o(r, 30, 2, 2, "r1") for r in swp), len(swb), sum(c3o(r, 30, 2, 2, "r1") for r in swb),
        len(swf), sum(c3o(r, 30, 2, 2, "r1") for r in swf)))
