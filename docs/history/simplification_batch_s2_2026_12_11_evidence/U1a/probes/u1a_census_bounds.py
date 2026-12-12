# python3 u1a_census_bounds.py <rows.tsv>...  (unit U1a, the rounding simplification batch's second session, 2026-12-11)
# The census's raw rows (unit U0, tree 65d772b; result/simplification_batch_s1_2026_12_11/U0/*.rows.tsv) read per
# instance in the adopted metric (ulps of the element-boundary scale S_elem in T): the worst distance of either arm
# from exact (d) and of CPU against CUDA (cc) over turns 1..3 on a coordinate set, for the instances of each of unit
# U1a's declarations as its guards place them (the misaligned markers left out: unit U5 makes them the identity).
import sys, math, csv
import numpy as np

def ulp(x, T):
    x = abs(float(x))
    if x == 0:
        return 0.0
    return float(np.spacing(np.float32(x))) if T == "Float32" else float(np.spacing(np.float64(x)))

def f(v):
    try:
        return float(v)
    except ValueError:
        return float("nan")

DECL = {
    "quarter/half turn": (["sbend at the half-turn edge", "sbend beyond the half-turn edge", "sbend quarter turn (F-162)",
                           "sbend quarter turn with pole faces", "sbend at the quarter-turn edge"], ["x", "px", "py", "z"]),
    "pitched frames (no marker)": (["pitched sextupole at x_offset 1 cm", "pitched sextupole inside the 0.0001 m offset edge",
                                    "sextupole of 1 m pitched by 10 mrad (a 5 mm pivot shift)"], ["x", "px", "py", "z"]),
    "translations (no marker)": (["octupole at x and y offsets 1 cm (R1-8)", "multipole at y_offset 1 cm", "elliptic strong beam at x_offset 1 cm",
                                  "sextupole translated beyond the 0.01 m edge", "pitched sextupole at x_offset 1 cm",
                                  "sextupole at x_offset 1 cm (R1-8)", "quadrupole with fringes at x and y offsets 1 cm",
                                  "supp: sextupole x_offset 0.0003 (the R1-8 sextupole)", "supp: octupole x and y offsets 0.0003 (the R1-8 octupole)",
                                  "supp: sextupole x_offset 0.001 (the R1-8 sextupole)", "supp: octupole x and y offsets 0.001 (the R1-8 octupole)",
                                  "supp: sextupole x_offset 0.003 (the R1-8 sextupole)", "supp: octupole x and y offsets 0.003 (the R1-8 octupole)"],
                                 ["x", "y"]),
    "solenoid": (["solenoid at the 3.14 rad per step edge", "solenoid beyond the 3.14 rad per step edge"], ["px", "py"]),
    "damping in maps": (["radiation damping in maps"], ["py"]),
    "faced bend tilted": (["backlog: sbend faces 0.1 with tilt 0.3 (_rot_xz radicand)"], ["z"]),
    "misaligned curved": (["added: fingerprint sbend_misaligned", "backlog: sbend faces 0.1 with tilt 0.3 (_rot_xz radicand)"],
                          ["px", "x", "z"]),
    "dk skew": (["drift-kick body under Forest-Ruth with a skew gradient k1s 1, 0.1 rad per step",
                 "drift-kick body under Forest-Ruth with a sextupole k2 5"], ["x", "px", "y", "py"]),
    "many steps": ([l for l in [] ], ["x", "px", "y", "z"]),
    "patch": (["backlog: patch angles 0.05 with offsets (_patch_map radicand)", "patch"], ["x", "y"]),
}
rows = []
for path in sys.argv[1:]:
    with open(path) as fh:
        lines = [l for l in fh if not l.startswith("#")]
    rd = csv.DictReader(lines, delimiter="\t")
    rows.extend(rd)
print("# " + " ".join(sys.argv[1:]))
many = lambda lab: ("nst 64" in lab or "nst 32" in lab) and ("twin" in lab or "dk body" in lab or "drift_kick" in lab)
misc = lambda lab: lab.startswith("supp2:") and ("sbend" in lab)
for name, (labels, coords) in DECL.items():
    for T in ("Float64", "Float32"):
        worst_d = worst_cc = 0.0
        per_t = {}
        where = ""
        for r in rows:
            lab = r["label"]
            inside = lab in labels or (name == "many steps" and many(lab)) or (name == "misaligned curved" and misc(lab))
            if not inside or r["T"] != T or r["c"] not in coords:
                continue
            t = int(r["t"])
            u = ulp(r["S_elem"], T)
            if u == 0 or math.isnan(u):
                continue
            d = max(f(r["d_cpu"]), f(r["d_gpu"]) if not math.isnan(f(r["d_gpu"])) else 0.0) / u
            cc = f(r["cc"]) / u if not math.isnan(f(r["cc"])) else 0.0
            pd, pc = per_t.get(t, (0.0, 0.0))
            per_t[t] = (max(pd, d), max(pc, cc))
            if d > worst_d:
                worst_d = d
                where = f"{lab} N {r['N']} t {t} {r['c']}"
            worst_cc = max(worst_cc, cc)
        b = lambda w: 2 ** math.ceil(math.log2(4 * w)) if w > 0 else 0
        print(f"{name} [{T}]: worst d {worst_d:.4g} ({where}) -> 4x pow2 {b(worst_d)}; worst cc {worst_cc:.4g} -> {b(worst_cc)}; per turn " +
              ", ".join(f"t{t} ({v[0]:.4g}, {v[1]:.4g})" for t, v in sorted(per_t.items())))
