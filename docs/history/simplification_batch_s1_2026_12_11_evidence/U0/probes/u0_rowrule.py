#!/usr/bin/env python3
"""U0: the row rule of the note's section 2 applied to today's 194 regime rows per precision (tree 65d772b), from the
census (u0_post.load, N = 2000) and the regime table's dump (rows_dump.tsv: each row's edge tag and line bound).
A row's reading: the largest over its judged turns (1..its turns) of max(X ratio, G ratio) in the NEW metric (X: each
arm's d_c / (C_A(P) max(envX_c, 1)); G: cc_c / (32 max(envT_c, 1))). The rule:
  - a declared class's guard edge (DECLARED_EDGES, argument): both sides kept (its inside and outside rows);
  - another edge: its inside row(s) kept where an outside row reads >= 0.5 (within a factor 2 of its bound), else the
    pair collapses to the outside row(s) (the inside rows dropped), the tag going;
  - an untagged row: kept (the census does not decide branch uniqueness; its reading is printed, flagged where >= 0.5);
  - a line-bound row: kept, judged directly (the line_bound field goes); the two not_measured lens rows: kept as ordinary
    rows (the metric's witnesses).
Usage: u0_rowrule.py "EDGE1,EDGE2,..." tag1 [tag2 ...]"""
import sys, math, collections
sys.path.insert(0, "/tmp/claude-octopus-sb1/U0/probes")
from u0_post import load

DECL = set(e for e in sys.argv[1].split(",") if e)
insts, rows, J = load(sys.argv[2:])
D = "/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U0"
reg = collections.OrderedDict()
for line in open(D + "/rows_dump.tsv"):
    if line.startswith("#") or line.startswith("source"):
        continue
    p = line.rstrip("\n").split("\t")
    if p[0] != "regime":
        continue
    reg[(p[1], p[2])] = dict(edge=p[3], side=p[4], line_bound=p[5])


def reading(label, T):
    k = (label, T, 2000)
    if k not in J:
        return None, "not judged"
    best = (0.0, "")
    for t, r in J[k].items():
        x = r["new"]["xratio"] if r["new"]["X"] is not None else 0.0
        g = r["new"]["gratio"]
        if x > best[0]:
            best = (x, f"X {x:.3g} ({r['new']['xc']}, t={t})")
        if g > best[0]:
            best = (g, f"G {g:.3g} ({r['new']['gc']}, t={t})")
    return best[0], best[1]


print(f"# u0_rowrule.py: declared guard edges {sorted(DECL)}; census tags {sys.argv[2:]}; tree 65d772b")
for T in ("Float64", "Float32"):
    rows_T = [(lab, d) for (lab, TT), d in reg.items() if TT == T]
    edges = collections.defaultdict(list)
    for lab, d in rows_T:
        if d["edge"] != "-":
            edges[d["edge"]].append((lab, d["side"]))
    keep_inside = {}
    for e, lst in edges.items():
        outs = [reading(l, T)[0] or 0.0 for l, s in lst if s == "outside"]
        keep_inside[e] = (e in DECL, max(outs) if outs else 0.0)
    nkeep = 0
    out = []
    for lab, d in rows_T:
        r, why = reading(lab, T)
        rr = "-" if r is None else f"{r:.3g}"
        if d["line_bound"] != "-":
            dec, reason = "keep", f"line ({d['line_bound']}): judged directly"
        elif d["edge"] == "-":
            dec, reason = "keep", "untagged" + (" (reads within a factor 2 of its bound)" if (r or 0) >= 0.5 else "")
        else:
            decl, outmax = keep_inside[d["edge"]]
            if decl:
                dec, reason = "keep", f"{d['edge']} {d['side']}: a declared class's guard"
            elif d["side"] == "outside":
                dec, reason = "keep", f"{d['edge']} outside: the collapsed pair's row"
            elif outmax >= 0.5:
                dec, reason = "keep", f"{d['edge']} inside: its outside row reads {outmax:.3g} of its bound (>= 0.5)"
            else:
                dec, reason = "collapse", f"{d['edge']} inside: its outside row reads {outmax:.3g} (< 0.5)"
        nkeep += dec == "keep"
        out.append(f"  {T} | {dec:8s} | {lab} | reading {rr} {why} | {reason}")
    print(f"\n== {T}: {len(rows_T)} rows, kept {nkeep}, collapsed {len(rows_T) - nkeep}; edges {len(edges)}: "
          f"surviving as declared guards {sorted(e for e in edges if e in DECL)}; "
          f"inside rows kept by the factor 2: {sorted(e for e, v in keep_inside.items() if not v[0] and v[1] >= 0.5)}")
    print("\n".join(out))
