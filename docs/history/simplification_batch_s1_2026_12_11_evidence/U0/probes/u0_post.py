#!/usr/bin/env python3
"""U0's census post-processor (tree 65d772b): reads the census runs' raw numbers (<tag>.inst.tsv, <tag>.rows.tsv, written
by u0_run.jl) and forms, per instance-precision, turn and coordinate, both metrics:
  TODAY  ulps of the reference's largest |c| at turn t (S_turn; CPU against CUDA in `_cross_backend_agreement`'s own
         scale, `cc_today`, as the class reader reads it);
  NEW    ulps of the element-boundary scale S_elem(t) (the reference's largest |c| at the input and every element exit up
         to t, recorded inside its run; CPU against CUDA, envT, envX and d all in it).
G: cc_c <= 32 max(envT_c, 1) on every coordinate, and no particle lost on one backend only.
X: d_c <= C_A(P) max(envX_c, 1) on both arms, C_A(P) = max(64, 16 sqrt(P)), P = element specs x t (also read with the
   triage's flat C_A = 64 in today's metric: the triage's own rule).
Categories (the triage's rule, worst coordinate decides): E (an arm not bitwise against itself at t), D (relative error
>= 0.1 against the reference, or a particle non-finite on an arm and finite in the reference), F (T1 outside 1/16..16
where the larger distance >= 8 ulps, or one arm far and the other within, differing more than 16 times), C (envX > 1024),
B (d > C_A max(envX, 1) with envX <= 1024), A otherwise; "noref" where no reference ran.
Untouched: a coordinate the reference returns bitwise equal to its widened input on every particle it keeps; an arm
moving it there is red (count, largest move in ulps of S_elem).
Usage: u0_post.py OUT_PREFIX tag1 [tag2 ...]  (reads the tags' files in the census output directory)."""
import sys, os, math, collections
import numpy as np

D = "/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U0"
COORDS = ["x", "px", "y", "py", "z", "pz"]
C_X = 1024.0
REL_D = 0.1
T1W, T1F = 16.0, 8.0


def eps(T, s):
    if not (s > 0) or math.isinf(s) or math.isnan(s):
        return float("nan")
    return float(np.spacing(np.float32(s))) if T == "Float32" else float(np.spacing(np.float64(s)))


def ca(P):
    return max(64.0, 16.0 * math.sqrt(P))


def fnum(v):
    return float("nan") if v in ("nan", "missing", "") else float(v)


def read(tags):
    insts, rows = {}, collections.defaultdict(dict)
    for tag in tags:
        with open(os.path.join(D, tag + ".inst.tsv")) as f:
            hdr = None
            for line in f:
                if line.startswith("#"):
                    continue
                p = line.rstrip("\n").split("\t")
                if hdr is None:
                    hdr = p
                    continue
                r = dict(zip(hdr, p))
                insts[(r["label"], r["T"], int(r["N"]))] = r
        with open(os.path.join(D, tag + ".rows.tsv")) as f:
            hdr = None
            for line in f:
                if line.startswith("#"):
                    continue
                p = line.rstrip("\n").split("\t")
                if hdr is None:
                    hdr = p
                    continue
                r = dict(zip(hdr, p))
                key = (r["label"], r["T"], int(r["N"]))
                rows[key][(int(r["t"]), r["c"])] = r
    return insts, rows


def judge(inst, rws, T, twin_rws=None):
    """Per turn: a dict with both metrics' numbers per coordinate, verdicts and categories."""
    # P per turn: the reference's element exits per turn as the hook counted them (a spec is one runtime op; a `:line`
    # spec's members each one), else the driver's spec count
    P1 = int(inst["P1"])
    ho, tu = int(inst["hook_ops"]), int(inst["turns"])
    if ho > 0 and tu > 0 and ho % tu == 0:
        P1 = ho // tu
    inst["P1_used"] = P1
    out = {}
    turns = sorted({t for (t, c) in rws})
    has_ref = inst["ref"] == "big256"
    for t in turns:
        res = {"t": t, "P": P1 * t, "CA": ca(P1 * t)}
        per = {}
        for c in COORDS:
            r = rws[(t, c)]
            S_turn, S_elem, S_in = fnum(r["S_turn"]), fnum(r["S_elem"]), fnum(r["S_in"])
            e_today, e_new = eps(T, S_turn), eps(T, S_elem)
            dcpu, dgpu = fnum(r["d_cpu"]), fnum(r["d_gpu"])
            envX, envT, cc = fnum(r["envX"]), fnum(r["envT"]), fnum(r["cc"])
            q = {}
            for m, e in (("today", e_today), ("new", e_new)):
                def u(v):
                    if math.isnan(v):
                        return float("nan")
                    if v == 0:
                        return 0.0
                    return v / e if e > 0 else float("inf")
                q[m] = dict(dcpu=u(dcpu), dgpu=u(dgpu), envX=u(envX), envT=u(envT), cc=u(cc))
            # today's CPU-CUDA is the class reader's own (agreement scale); envT today in S_turn
            q["today"]["cc"] = fnum(r["cc_today"]) if not math.isnan(cc) else float("nan")
            per[c] = dict(q=q, S_turn=S_turn, S_elem=S_elem, S_in=S_in,
                          rel_cpu=(dcpu / S_turn if S_turn > 0 else (0.0 if dcpu == 0 else float("inf"))) if not math.isnan(dcpu) else float("nan"),
                          rel_gpu=(dgpu / S_turn if S_turn > 0 else (0.0 if dgpu == 0 else float("inf"))) if not math.isnan(dgpu) else float("nan"),
                          lost_cpu=fnum(r["lost_cpu"]), lost_gpu=fnum(r["lost_gpu"]), lost_one=int(float(r["cc_lost_one"])),
                          E_cpu=r["E_cpu"] == "true", E_gpu=r["E_gpu"] == "true",
                          untouched=r["untouched"] == "true", un_cpu_n=int(float(r["un_cpu_n"])), un_cpu_m=fnum(r["un_cpu_m"]),
                          un_gpu_n=int(float(r["un_gpu_n"])), un_gpu_m=fnum(r["un_gpu_m"]))
        res["per"] = per
        for m in ("today", "today64", "new"):
            qm = "today" if m == "today64" else m
            CA = 64.0 if m == "today64" else res["CA"]
            # G
            gratio, gc = 0.0, None
            for c in COORDS:
                v = per[c]["q"][qm]
                if math.isnan(v["cc"]):
                    continue
                rr = v["cc"] / (32.0 * max(v["envT"] if not math.isnan(v["envT"]) else 1.0, 1.0))
                if rr > gratio:
                    gratio, gc = rr, c
            lost_one = sum(per[c]["lost_one"] for c in COORDS)
            G = None if gc is None and all(math.isnan(per[c]["q"][qm]["cc"]) for c in COORDS) else (gratio <= 1.0 and lost_one == 0)
            # X and category
            cat, reason = "A", ""
            xratio, xc, xarm = 0.0, None, None
            E = any(per[c]["E_cpu"] or per[c]["E_gpu"] for c in COORDS)
            Dflag = False
            F = False
            if has_ref:
                for c in COORDS:
                    for arm in ("cpu", "gpu"):
                        rel = per[c]["rel_" + arm]
                        if not math.isnan(rel) and rel >= REL_D:
                            Dflag = True; reason += f"D: {arm} {c} rel {rel:.2g}; "
                        if per[c]["lost_" + arm] > 0:
                            Dflag = True; reason += f"D: {arm} {c} non-finite on {int(per[c]['lost_'+arm])}; "
                far = []
                for c in COORDS:
                    v = per[c]["q"][qm]
                    X = v["envX"] if not math.isnan(v["envX"]) else 1.0
                    thr = CA * max(X, 1.0)
                    for arm in ("dcpu", "dgpu"):
                        if math.isnan(v[arm]):
                            continue
                        rr = v[arm] / thr
                        if rr > xratio:
                            xratio, xc, xarm = rr, c, arm
                    d = max(v["dcpu"], v["dgpu"] if not math.isnan(v["dgpu"]) else 0.0)
                    if d > thr:
                        far.append((d / thr, c, thr))
                if far:
                    _, c, thr = max(far)
                    v = per[c]["q"][qm]
                    a, b = v["dcpu"], v["dgpu"]
                    one_sided = (not math.isnan(b)) and min(a, b) <= thr and max(a, b) > T1W * max(min(a, b), 1.0)
                    X = v["envX"] if not math.isnan(v["envX"]) else float("nan")
                    if one_sided:
                        F = True; reason += f"F: only {'CPU' if a > b else 'CUDA'} far in {c} ({a:.3g} / {b:.3g} vs {thr:.3g}); "
                    elif math.isnan(X) or X <= C_X:
                        cat = "B"; reason += f"B: {c} {max(a, b if not math.isnan(b) else 0):.4g} vs {thr:.4g} (envX {X:.3g}); "
                maxX = max((per[c]["q"][qm]["envX"] for c in COORDS if not math.isnan(per[c]["q"][qm]["envX"])), default=float("nan"))
                if not math.isnan(maxX) and maxX > C_X and cat != "B":
                    cat = "C"; reason += f"C: envX {maxX:.4g}; "
                # T1 against the twin precision
                if twin_rws is not None and (t, "x") in twin_rws[1]:
                    tw_inst, tw = twin_rws
                    for c in COORDS:
                        for arm in ("d_cpu", "d_gpu"):
                            a32 = None
                    # done below with the twin's judged numbers (filled by caller)
            letter = "E" if E else ("D" if Dflag else ("F" if F else cat))
            if not has_ref:
                letter = "noref"
            res[m] = dict(G=G, gratio=gratio, gc=gc, X=(xratio <= 1.0) if has_ref else None, xratio=xratio, xc=xc, xarm=xarm,
                          cat=letter, reason=reason)
        # untouched
        reds = []
        for c in COORDS:
            p = per[c]
            if p["untouched"]:
                for arm in ("cpu", "gpu"):
                    n = p["un_%s_n" % arm]
                    if n > 0:
                        e = eps(T, p["S_elem"])
                        reds.append((c, arm, n, p["un_%s_m" % arm] / e if e > 0 else float("inf")))
        res["untouched"] = [c for c in COORDS if per[c]["untouched"]]
        res["untouched_reds"] = reds
        out[t] = res
    return out


def t1_apply(J, key, twin_key):
    """T1: per arm and coordinate the Float32 distance over the Float64 distance, each in its own ulps; F where outside
    1/16..16 with the larger >= 8 ulps. Applied to both precisions' judged records, per metric."""
    if twin_key not in J or key not in J:
        return
    a, b = J[key], J[twin_key]
    T = key[1]
    r32, r64 = (a, b) if T == "Float32" else (b, a)
    for t in a:
        if t not in b:
            continue
        for m in ("today", "today64", "new"):
            qm = "today" if m == "today64" else m
            worst = 1.0
            fl = []
            for arm in ("dcpu", "dgpu"):
                for c in COORDS:
                    x32 = r32[t]["per"][c]["q"][qm][arm]
                    x64 = r64[t]["per"][c]["q"][qm][arm]
                    if math.isnan(x32) or math.isnan(x64):
                        continue
                    if max(x32, x64) < T1F:
                        continue
                    ratio = x32 / max(x64, 0.5)
                    if abs(math.log(ratio)) > abs(math.log(worst)):
                        worst = ratio
                    if ratio > T1W or ratio < 1 / T1W:
                        fl.append(f"T1 {arm} {c} {x32:.3g}/{x64:.3g}")
            a[t][m]["T1"] = worst
            if fl and a[t][m]["cat"] in ("A", "B", "C"):
                a[t][m]["cat"] = "F"
                a[t][m]["reason"] += "F: " + "; ".join(fl) + "; "


def load(tags):
    insts, rows = read(tags)
    J = {}
    for key, inst in insts.items():
        if inst["error"] != "-" or key not in rows:
            continue
        J[key] = judge(inst, rows[key], key[1])
    for key in list(J):
        tw = (key[0], "Float32" if key[1] == "Float64" else "Float64", key[2])
        t1_apply(J, key, tw)
    return insts, rows, J


if __name__ == "__main__":
    prefix = sys.argv[1]
    insts, rows, J = load(sys.argv[2:])
    with open(prefix + ".summary.tsv", "w") as f:
        f.write("# u0_post.py " + " ".join(sys.argv[1:]) + "\n")
        f.write("\t".join(["label", "T", "N", "turns", "P1", "t", "cat_today64", "cat_today", "cat_new", "X_today/bound", "X_new/bound", "worst_c_new",
                           "G_today", "G_new", "cc/32envT_new", "untouched", "untouched_reds", "ref_ok", "reason_new"]) + "\n")
        for key in sorted(J):
            inst = insts[key]
            for t, r in sorted(J[key].items()):
                f.write("\t".join(str(x) for x in [key[0], key[1], key[2], inst["turns"], inst.get("P1_used", inst["P1"]), t, r["today64"]["cat"], r["today"]["cat"], r["new"]["cat"],
                        f"{r['today']['xratio']:.3g}", f"{r['new']['xratio']:.3g}", f"{r['new']['xc']}:{r['new']['xarm']}",
                        r["today"]["G"], r["new"]["G"], f"{r['new']['gratio']:.3g}:{r['new']['gc']}", ",".join(r["untouched"]),
                        ";".join(f"{c}/{a}/{n}/{m:.3g}" for c, a, n, m in r["untouched_reds"]), inst["ref_ok"], r["new"]["reason"]]) + "\n")
    print("wrote", prefix + ".summary.tsv", len(J), "instance-precisions")
