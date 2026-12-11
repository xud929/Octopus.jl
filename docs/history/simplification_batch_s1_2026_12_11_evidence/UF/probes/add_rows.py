# UF: add the four new b0 + kn[1] cases' digests (from the fixed tree's run) to the committed table, each block's
# rows after its sbend_knob_k1 row, and a header line naming them; every other row unchanged.
# run: python3 -I add_rows.py <table> <fp_new/digests.tsv>
import sys
table, new = sys.argv[1], sys.argv[2]
NEW = ("sbend_b0_kn1_faces", "sbend_b0_kn1_faces_dk", "sbend_b0_kn1_nofringe", "sbend_b0_kn1_total_zero_faces")
rows = {}
for line in open(new):
    if line.startswith("#"):
        continue
    f = line.rstrip("\n").split("\t")
    if f[2] in NEW:
        rows.setdefault((f[0], f[1]), []).append(line)
lines = open(table).read().splitlines(keepends=True)
header = [l for l in lines if l.startswith("#")]
body = [l for l in lines if not l.startswith("#")]
note = ("# addendum (the rounding simplification batch's unit UF, 2026-12-11): four cases added, every earlier row unchanged "
        "(94781b4 and UF's tree each reproduce all 344 of them on this machine, CPU and CUDA, `stored`; `compare` against "
        "94781b4: 352 arrays bitwise, 8 moved): sbend_b0_kn1_faces and sbend_b0_kn1_total_zero_faces, the `:exact` "
        "bends whose dipole is split between b0 and kn[1] with pole faces and the dipole fringe, moved on purpose "
        "(the faces and the edge read b0 + kn[1], PTC's total BN(1), where they read b0 alone): 3 turns, max |a - b| "
        "against 94781b4, identical to three digits CPU and CUDA, Float64 and Float32: the first x 4.44e-6, px 1.38e-6, "
        "y 3.16e-6, py 8.95e-7, z 5.7e-7 (2.0e13 / 2.5e13 / 1.5e13 / 3.3e13 / 3.3e11 Float64 ulps of scale; 38170 / "
        "47380 / 27170 / 61540 / 613 Float32), the second (a total of zero: its face pair now left out) x 3.52e-3, "
        "px 4.83e-3, y 4.19e-5, py 6.0e-6, z 1.04e-3; their `:drift_kick` twin (sbend_b0_kn1_faces_dk) and the "
        "magnet without faces or edge (sbend_b0_kn1_nofringe) bitwise; the rows below are UF's tree's.\n")
out = header[:-1] + [note] + header[-1:]
for l in body:
    out.append(l)
    f = l.split("\t")
    if f[2] == "sbend_knob_k1":
        out.extend(rows.pop((f[0], f[1])))
assert not rows, rows
open(table, "w").write("".join(out))
