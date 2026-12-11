#!/usr/bin/env python3
"""U0: the declared instances and their witnesses as the census proposes them (tree 65d772b), for the cost's lazy total
with declarations (u0_costs.py). A declared instance: an instance-precision inside a proposed declaration (label regex,
precisions); its witness: the inside instance farthest beyond C_A(P) max(envX,1) (new metric) per declaration and
precision. Writes declared.txt and witness.txt next to the outputs. Usage: u0_declared_sets.py tag..."""
import sys, re, math
sys.path.insert(0, "/tmp/claude-octopus-sb1/U0/probes")
from u0_post import load, COORDS
DECL = [
    ("quarter/half turn", [r"^sbend quarter turn", r"^sbend at the quarter-turn edge$", r"^sbend at the half-turn edge$", r"^sbend beyond the half-turn edge$"], ("Float64", "Float32")),
    ("pitched frames", [r"pitch"], ("Float64", "Float32")),
    ("1 cm translations", [r"at x_offset 1 cm", r"offsets? 1 cm", r"at y_offset 1 cm", r"translated beyond the 0\.01 m edge"], ("Float64", "Float32")),
    ("solenoid at pi per step", [r"^solenoid at the 3\.14", r"^solenoid beyond the 3\.14"], ("Float64", "Float32")),
    ("damping in dispersion maps", [r"^radiation damping in maps$"], ("Float64", "Float32")),
    ("faced bend tilted 0.3, Float32", [r"faces 0\.1 with tilt 0\.3"], ("Float32",)),
    ("strong beams near round + device algorithm, Float64", [r"strong beam", r"strong_beam", r"composed line"], ("Float64",)),
    ("sbend_misaligned", [r"fingerprint sbend_misaligned"], ("Float64", "Float32")),
    ("dk skew content", [r"skew gradient k1s 1"], ("Float64", "Float32")),
    ("patch with offsets and angles", [r"patch angles 0\.05 with offsets"], ("Float64", "Float32")),
    ("dk/exact body at nst 64, order 4", [r"faces twin (drift_kick|exact)"], ("Float64", "Float32")),
]
insts, rows, J = load(sys.argv[1:])
D = "/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U0"
dec = open(D + "/declared.txt", "w"); wit = open(D + "/witness.txt", "w")
dec.write("# u0_declared_sets.py: the declared instances (label, precision, declaration)\n")
wit.write("# u0_declared_sets.py: one witness per declaration and precision (label, precision, declaration, X ratio)\n")
for name, rxs, precs in DECL:
    for T in precs:
        ks = [k for k in J if k[1] == T and k[2] == 2000 and any(re.search(r, k[0]) for r in rxs)]
        best = (0, None)
        for k in ks:
            dec.write(f"{k[0]}\t{T}\t{name}\n")
            x = max(J[k][t]["new"]["xratio"] for t in J[k])
            if x > best[0]:
                best = (x, k)
        if best[1] is not None and best[0] > 1:
            wit.write(f"{best[1][0]}\t{T}\t{name}\t{best[0]:.3g}\n")
dec.close(); wit.close()
print(open(D + "/witness.txt").read())
