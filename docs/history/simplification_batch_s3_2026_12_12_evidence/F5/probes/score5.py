#!/usr/bin/env python3
# F5 (2026-12-12): score C3o (30 passes, margin 2, probe 1e-4) at several loss amplitudes for both models, on the
# output of grids5.jl. Units U6's and U7's truths and classes (U6's score.py, U7's score2.py), read at a loss
# amplitude A for the probe and the beam alike:
#   truth P at A: the probe at 1e-4 over 100 passes and the class point's 400 particles over 100 passes, "lost" =
#   non-finite or |x| or |y| beyond A at a pass's end. SW: the drift-kick model loses the probe or a particle where the
#   twin keeps both (a silent loss when not warned); MNW: it keeps both (a false alarm when warned); ACC: both lose the
#   probe, the drift-kick model before half the twin's pass; IND: the rest.
#   C3o at A: in scope, the drift-kick probe lost at A within 30 passes, the twin's at A at least twice as late or never
#   (within 100).
# Sections: (1) the reproduction of U6's and U7's counts (criterion and truth at 1 m, and the kernel's rule), with the
# implementation's verdict beside the harness's; (2) U7's twin off-axis counts; (3) the per-grid table for each
# criterion amplitude against the truth at the same amplitude and at 1 m; (4) every instance whose verdict changes
# between 1 m and 0.1 m; (5) the named cases (R1-1's, plan step 9d's, the order-2 row's eight).
# usage: python3 score5.py <dir>/grids_*.tsv [--list] [--impl-at A]   (--impl-at: the amplitude the tree's own verdict
#        is compared with; 1.0 on the base)
import sys, collections

LOSS = ["0.05", "0.1", "0.2", "1.0", "Inf"]
IDX = {a: i for i, a in enumerate(LOSS)}
args = [a for a in sys.argv[1:]]
listing = "--list" in args
impl_at = "1.0"
if "--impl-at" in args:
    impl_at = args[args.index("--impl-at") + 1]
paths = [a for a in args if a.endswith(".tsv")]

rows = []
bad = collections.Counter()
for path in paths:
    for line in open(path):
        if line.startswith("grid\t"):
            continue
        f = line.rstrip("\n").split("\t")
        if len(f) < 12:
            bad[f[3] if len(f) > 3 else "short"] += 1
            continue
        iv = f[11].split(",")
        rows.append(dict(g=f[0], order=int(f[1]), label=f[2], route=f[3], scope=f[4] == "1",
                         kd=[int(x) for x in f[5].split(",")], md=float(f[6]),
                         kt=[int(x) for x in f[7].split(",")], mt=float(f[8]),
                         bd=[int(x) for x in f[9].split(",")], bt=[int(x) for x in f[10].split(",")],
                         iscope=iv[0] == "1", iwarn=iv[1] == "1", ilost=int(iv[2]), itwin=int(iv[3]), ineed=iv[4]))
print("rows read:", len(rows), "; not measured:", dict(bad))

def truth(r, a):
    i = IDX[a]
    kd, kt, bd, bt = r["kd"][i], r["kt"][i], r["bd"][i], r["bt"][i]
    if kd == 0 and bd == 400:
        return "MNW"
    if (kd > 0 or bd < 400) and kt == 0 and bt == 400:
        return "SW"
    if kd > 0 and kt > 0 and kd < kt / 2:
        return "ACC"
    return "IND"

def c3o(r, a, n=30, m=2):
    i = IDX[a]
    kd, kt = r["kd"][i], r["kt"][i]
    return r["scope"] and 0 < kd <= n and (kt == 0 or kt >= m * kd)

def counts(rs, ca, ta):
    c = collections.Counter()
    for r in rs:
        t = truth(r, ta)
        c[t] += 1
        if c3o(r, ca):
            c[t + "w"] += 1
            c["warned"] += 1
    return c

def fmtc(c):
    return "warned %4d | SW %4d silent %3d | MNW %4d warned %3d | ACC %4d warned %4d | IND %4d warned %4d" % (
        c["warned"], c["SW"], c["SW"] - c["SWw"], c["MNW"], c["MNWw"], c["ACC"], c["ACCw"], c["IND"], c["INDw"])

GROUPS = [("G1", 4), ("G2", 4), ("G3", 4), ("FX1a", 4), ("FX1b", 4), ("FX1a", 2), ("FX1b", 2),
          ("G1o2", 2), ("G2o2", 2), ("G3o2", 2), ("IG2a", 2), ("IG2b", 2)]
groups = collections.OrderedDict(("%s/o%d" % (g, o), [r for r in rows if r["g"] == g and r["order"] == o]) for g, o in GROUPS)
print("instances per grid:", {k: len(v) for k, v in groups.items()})

print("\n==== (1) reproduction: C3o n=30 m=2 a=1e-4, criterion and truth P at the same rule (U6's score.out, U7's score2.out) ====")
for a, name in (("1.0", "R1's 1 m"), ("Inf", "the kernel's (non-finite)")):
    print("  -- loss rule: %s" % name)
    for k, rs in groups.items():
        print("  %-9s %5d  %s" % (k, len(rs), fmtc(counts(rs, a, a))))
print("\n  the implementation's own verdict (impl column) against the harness's C3o at %s m:" % impl_at)
for k, rs in groups.items():
    agree = sum(1 for r in rs if r["iwarn"] == c3o(r, impl_at))
    scope = sum(1 for r in rs if r["iscope"] == r["scope"])
    lost = sum(1 for r in rs if (not r["iwarn"]) or r["ilost"] == r["kd"][IDX[impl_at]])
    twin = sum(1 for r in rs if (not r["iwarn"]) or r["itwin"] == r["kt"][IDX[impl_at]])
    print("  %-9s verdict agrees %5d of %5d, scope %5d, lost pass %5d, twin pass %5d" % (k, agree, len(rs), scope, lost, twin))
    for r in rs:
        if r["iwarn"] != c3o(r, impl_at):
            print("     DISAGREE %s %s impl %s harness kd %s kt %s" % (k, r["label"], (r["iwarn"], r["ilost"], r["itwin"]), r["kd"], r["kt"]))

print("\n==== (2) U7's twin off-axis count: of the instances C3o at 1 m warns that truth P at 1 m calls SW, the twin's max |x|,|y| (twinamp.out) ====")
bands = [(0, 1e-3, "<1 mm"), (1e-3, 1e-2, "1 mm-1 cm"), (1e-2, 1e-1, "1-10 cm"), (1e-1, 1.0001, "10 cm-1 m")]
for k, rs in groups.items():
    s = [r for r in rs if c3o(r, "1.0") and truth(r, "1.0") == "SW"]
    if not s:
        continue
    c = collections.Counter()
    for r in s:
        for lo, hi, nm in bands:
            if lo <= r["mt"] < hi:
                c[nm] += 1
    print("  %-9s warned SW %3d, the twin's max %s" % (k, len(s), ", ".join("%s %d" % (nm, c[nm]) for _, _, nm in bands)))

print("\n==== (3) per grid, C3o at each loss amplitude A (both models), against truth P at A and at 1 m ====")
print("  off-axis survivals: warned instances whose verdict rests on the twin keeping the probe (twin never lost at A)")
print("  while it carries it beyond 0.1 m (and within 1 m)")
for k, rs in groups.items():
    print("  -- %s, %d instances" % (k, len(rs)))
    for a in ("1.0", "0.2", "0.1", "0.05"):
        oas = sum(1 for r in rs if c3o(r, a) and r["kt"][IDX[a]] == 0 and r["mt"] > 0.1)
        print("    C3o@%-4s truth@%-4s %s | off-axis %3d" % (a, a, fmtc(counts(rs, a, a)), oas))
        if a != "1.0":
            print("    C3o@%-4s truth@1.0  %s" % (a, fmtc(counts(rs, a, "1.0"))))

def tag(r):
    return "%s %s" % ("%s/o%d" % (r["g"], r["order"]), r["label"])

def desc(r):
    return "kd %s kt %s dk_max %.3g tw_max %.3g beam dk %s tw %s" % (r["kd"][1:4], r["kt"][1:4], r["md"], r["mt"], r["bd"][1:4], r["bt"][1:4])

print("\n==== (4) the verdict changes, C3o@1.0 -> C3o@0.1 (counts; every instance listed with --list) ====")
print("  per change: truth at 1 m -> truth at 0.1 m; 'tw>0.1' = the twin carries the probe beyond 0.1 m within the 100 passes")
for k, rs in groups.items():
    lost_w = [r for r in rs if c3o(r, "1.0") and not c3o(r, "0.1")]
    new_w = [r for r in rs if not c3o(r, "1.0") and c3o(r, "0.1")]
    c1 = collections.Counter((truth(r, "1.0"), truth(r, "0.1"), r["mt"] > 0.1 or r["kt"][IDX["1.0"]] > 0) for r in lost_w)
    c2 = collections.Counter((truth(r, "1.0"), truth(r, "0.1")) for r in new_w)
    print("  %-9s warning removed %4d %s" % (k, len(lost_w), dict(c1)))
    print("  %-9s warning added   %4d %s" % (k, len(new_w), dict(c2)))
    if listing:
        for r in lost_w:
            print("      removed  %-60s %s->%s %s" % (tag(r), truth(r, "1.0"), truth(r, "0.1"), desc(r)))
        for r in new_w:
            print("      added    %-60s %s->%s %s" % (tag(r), truth(r, "1.0"), truth(r, "0.1"), desc(r)))

print("\n==== (4b) silent losses: SW not warned, by (criterion, truth); new ones against the base (C3o@1, truth@1) ====")
for a in ("0.2", "0.1", "0.05"):
    print("  -- C3o@%s" % a)
    for k, rs in groups.items():
        base = set(id(r) for r in rs if truth(r, "1.0") == "SW" and not c3o(r, "1.0"))
        same = [r for r in rs if truth(r, a) == "SW" and not c3o(r, a)]
        at1 = [r for r in rs if truth(r, "1.0") == "SW" and not c3o(r, a)]
        new_same = [r for r in same if id(r) not in base]
        new_at1 = [r for r in at1 if id(r) not in base]
        genuine = [r for r in new_at1 if r["mt"] <= 0.1]
        print("  %-9s base silent %3d | truth@%-4s silent %3d (not silent on the base %3d) | truth@1 silent %3d (new %3d, of which the twin within 0.1 m %d)" % (
            k, len(base), a, len(same), len(new_same), len(at1), len(new_at1), len(genuine)))
        if a == "0.1":
            for r in new_same + genuine:
                print("      NEW SILENT %-60s %s" % (tag(r), desc(r)))

print("\n==== (4c) the truth held fixed: silent losses of C3o@1.0 against C3o@A on the same truth ====")
print("  'added' = silent under C3o@A and warned under C3o@1.0; 'twin>0.1' = of those, the twin carries the probe beyond 0.1 m")
for a in ("0.2", "0.1", "0.05"):
    for ta in (a, "1.0"):
        tot = collections.Counter()
        print("  -- C3o@1.0 vs C3o@%s, truth@%s" % (a, ta))
        for k, rs in groups.items():
            sw = [r for r in rs if truth(r, ta) == "SW"]
            s1 = set(id(r) for r in sw if not c3o(r, "1.0"))
            sa = [r for r in sw if not c3o(r, a)]
            added = [r for r in sa if id(r) not in s1]
            removed = len(s1) - sum(1 for r in sa if id(r) in s1)
            off = sum(1 for r in added if r["mt"] > 0.1)
            tot.update(dict(sw=len(sw), s1=len(s1), sa=len(sa), added=len(added), removed=removed, off=off))
            print("  %-9s SW %4d | silent C3o@1.0 %3d, C3o@%-4s %3d | added %3d (twin>0.1 %3d), no longer silent %3d" % (
                k, len(sw), len(s1), a, len(sa), len(added), off, removed))
            if a == "0.1" and listing:
                for r in added:
                    if r["mt"] <= 0.1:
                        print("      ADDED, twin within 0.1 m: %-60s %s" % (tag(r), desc(r)))
        print("  %-9s SW %4d | silent C3o@1.0 %3d, C3o@%-4s %3d | added %3d (twin>0.1 %3d), no longer silent %3d" % (
            "all", tot["sw"], tot["s1"], a, tot["sa"], tot["added"], tot["off"], tot["removed"]))

print("\n==== (4c') every silent loss of C3o@0.1 against the truth at 0.1 m ====")
for k, rs in groups.items():
    for r in rs:
        if truth(r, "0.1") == "SW" and not c3o(r, "0.1"):
            print("  %-60s silent under C3o@1.0 on this truth too: %s | %s" % (tag(r), not c3o(r, "1.0"), desc(r)))

print("\n==== (4d) false alarms: MNW warned, per criterion, against the truth at the same amplitude and at 1 m (all grids) ====")
for a in ("1.0", "0.2", "0.1", "0.05"):
    for ta in sorted(set((a, "1.0")), reverse=True):
        mnw = sum(1 for r in rows if truth(r, ta) == "MNW")
        fa = sum(1 for r in rows if truth(r, ta) == "MNW" and c3o(r, a))
        sw = sum(1 for r in rows if truth(r, ta) == "SW")
        sil = sum(1 for r in rows if truth(r, ta) == "SW" and not c3o(r, a))
        oas = sum(1 for r in rows if c3o(r, a) and r["kt"][IDX[a]] == 0 and r["mt"] > 0.1)
        w = sum(1 for r in rows if c3o(r, a))
        print("  C3o@%-4s truth@%-4s warned %5d | SW %4d silent %3d | MNW %5d warned %4d | off-axis survivals %3d" % (a, ta, w, sw, sil, mnw, fa, oas))
    # the dk model's excursion on the false alarms against the 1 m truth
    if a != "1.0":
        ex = [r["md"] for r in rows if truth(r, "1.0") == "MNW" and c3o(r, a)]
        if ex:
            ex.sort()
            print("     the drift-kick probe's max |x|,|y| on those (1 m truth) false alarms: min %.3g, median %.3g, max %.3g" % (
                ex[0], ex[len(ex) // 2], ex[-1]))

print("\n==== (5) the named cases ====")
named = [("G1/o4", "angle=1.0 k1=-1.0 nst=1", "R1-1 silent loss"), ("G1/o4", "angle=0.6 k1=0.0 nst=1", "R1-1 silent loss"),
         ("G1/o4", "angle=1.2 k1=0.0 nst=2", "R1-1 silent loss"), ("G1/o4", "angle=0.8 k1=-0.3 nst=1", "R1-1 survivor"),
         ("G1/o4", "angle=0.8 k1=-1.0 nst=1", "R1-1 survivor"), ("G1/o4", "angle=0.8 k1=0.0 nst=1", "9d warned"),
         ("G1/o4", "angle=1.0 k1=0.0 nst=1", "9d warned"), ("G1/o4", "angle=1.2 k1=0.3 nst=2", "9d warned"),
         ("G1/o4", "angle=0.6 k1=0.3 nst=1", "9d warned"), ("G1/o4", "angle=1.2 k1=0.0 nst=1", "9d remedy 3"),
         ("G1/o4", "angle=0.2 k1=0.0 nst=1", "9d silent")]
for angle, nst, k1 in ((0.8, 4, -1.0), (1.0, 4, -2.0), (1.0, 6, -2.0), (1.0, 8, -2.0), (1.2, 6, -3.0), (1.2, 8, -3.0),
                       (1.4, 6, -3.0), (1.4, 8, -3.0)):
    named.append(("FX1b/o2", "angle=%s nst=%d k1=%s kfac=1.001" % (angle, nst, k1), "order-2 row's eight"))
named.append(("G1o2/o2", "angle=0.8 k1=0.0 nst=1", "U7 order-2 silent"))
byk = {(("%s/o%d" % (r["g"], r["order"])), r["label"]): r for r in rows}
for k, lab, what in named:
    r = byk.get((k, lab))
    if r is None:
        print("  %-20s %-9s %-40s NOT IN THE GRIDS" % (what, k, lab))
        continue
    print("  %-20s %-9s %-40s C3o@1 %d C3o@0.1 %d C3o@0.2 %d C3o@0.05 %d | truth@1 %s @0.1 %s | impl %s,%s,%s,%s | %s" % (
        what, k, lab, c3o(r, "1.0"), c3o(r, "0.1"), c3o(r, "0.2"), c3o(r, "0.05"), truth(r, "1.0"), truth(r, "0.1"),
        int(r["iwarn"]), r["ilost"], r["itwin"], r["ineed"], desc(r)))
