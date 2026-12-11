# UF: the moved fingerprint cases' max |a - b| per coordinate in absolute units (the compare prints ulps of scale).
# run: python3 -I fp_abs.py <dirA> <dirB>
import sys, struct, os
a, b = sys.argv[1], sys.argv[2]
NP = 4096
for sub, fmt, size in (("CPUThreadsBackend_Float64", "d", 8), ("CUDABackend_Float64", "d", 8),
                       ("CPUThreadsBackend_Float32", "f", 4), ("CUDABackend_Float32", "f", 4)):
    for case in ("sbend_b0_kn1_faces", "sbend_b0_kn1_total_zero_faces", "sbend_b0_kn1_faces_dk", "sbend_b0_kn1_nofringe"):
        xa = open(os.path.join(a, sub, case + ".bin"), "rb").read()
        xb = open(os.path.join(b, sub, case + ".bin"), "rb").read()
        va = struct.unpack("%d%s" % (6 * NP, fmt), xa)
        vb = struct.unpack("%d%s" % (6 * NP, fmt), xb)
        out = []
        for k, n in enumerate(("x", "px", "y", "py", "z", "pz")):
            d = max(abs(va[k * NP + i] - vb[k * NP + i]) for i in range(NP))
            s = max(abs(vb[k * NP + i]) for i in range(NP))
            out.append("%s %.3g (scale %.3g)" % (n, d, s))
        print(sub, case, "bitwise" if xa == xb else "moved", "; ".join(out))
