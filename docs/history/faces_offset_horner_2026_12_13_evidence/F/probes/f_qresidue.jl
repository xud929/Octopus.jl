# numactl --cpunodebind=1 --membind=1 jl-F --project=<tree> --threads=4 f_qresidue.jl (unit F, the faces' offset
# session, 2026-12-13; review lead RV4-8): the quantity the misaligned curved element's x and px reading follows. For
# the curved instances of f_read.jl's scan `curvedall` (unit P's two bends at its pitches, unit D's six curved bodies at
# its offsets and rolls; labels as f_read.jl writes them), the compiled frames' axes against their 256-bit composition
# (`_cross_backend_in_precision(., BigFloat)`): the largest |Q - Q256| over the nine entries of qin and qout in units of
# eps(T), and whether the axes are exactly the identity; to be joined with the reader's readings (f_read.jl's SUM
# lines, `F/out/curved400_new.out`) by label (f_qjoin.py).
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)
for T in (Float64, Float32)
    P(s) = O._cross_backend_in_precision(s, T)
    edge_in(e) = (t = T(e); Float64(t) > e ? Float64(prevfloat(t)) : e)
    todo = Tuple{String,Any}[]
    for (lab, f) in (("sbend L 1 angle 0.1 nst 4, x", p -> SBendSpec(L=1.0, angle=0.1, nst=4, x_pitch=p)),
                     ("sbend L 3 angle 0.3 k1 0.2 nst 8 o4, y", p -> SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, y_pitch=p))),
        p in (1.0e-8, 1.0e-7, 3.0e-7, 1.0e-6, 3.0e-6, 1.0e-5, 2.0e-5, 3.0e-5, 4.0e-5, 5.0e-5, 6.0e-5, 6.1e-5,
              6.2e-5, 7.0e-5, 8.0e-5, 9.0e-5, 1.0e-4, 1.2e-4, 1.5e-4, 2.0e-4, 2.5e-4, 3.0e-4, 4.0e-4, 5.0e-4, 6.0e-4,
              8.0e-4, 1.0e-3, 2.0e-3, 5.0e-3, edge_in(1.0e-2))
        push!(todo, ("pitch $(p): $(lab)", f(p)))
    end
    for (lab, f) in (("sbend L 1 angle 0.1 nst 2", kw -> SBendSpec(; L=1.0, angle=0.1, nst=2, kw...)),
                     ("sbend L 1 angle 0.3 k1 0.5 nst 4", kw -> SBendSpec(; L=1.0, angle=0.3, k1=0.5, nst=4, kw...)),
                     ("sbend L 3 angle 0.3 k1 0.2 nst 8 o4", kw -> SBendSpec(; L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, kw...)),
                     ("sbend L 1.1 angle 0.198 faces 0.1", kw -> SBendSpec(; L=1.1, angle=0.198, e1=0.1, e2=0.1, nst=4, kw...)),
                     ("dk sbend L 1 angle 0.1 nst 4", kw -> SBendSpec(; L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, kw...)),
                     ("sbend L 0.5 angle 1e-3", kw -> SBendSpec(; L=0.5, angle=1.0e-3, kw...))),
        (ol, kw) in (("x_offset 1e-7", (x_offset=1.0e-7,)), ("x_offset 1e-5", (x_offset=1.0e-5,)), ("x_offset 1e-4", (x_offset=1.0e-4,)),
                     ("y_offset 1e-4", (y_offset=1.0e-4,)), ("x_offset 1e-3", (x_offset=1.0e-3,)), ("z_offset 1e-3", (z_offset=1.0e-3,)),
                     ("tilt 0.01", (tilt=0.01,)), ("tilt 0.3", (tilt=0.3,)))
        push!(todo, ("curved offset $(ol): $(lab)", f(kw)))
    end
    for (label, spec) in todo
        el = P(spec)
        op = only(O._rounding_compiled_ops(el)); op isa MisalignedElement || (op = op.inner)
        opb = only(O._rounding_compiled_ops(O._cross_backend_in_precision(el, BigFloat))); opb isa MisalignedElement || (opb = opb.inner)
        qerr = maximum(Float64(abs(BigFloat(a[k]) - b[k])) for (a, b) in ((op.qin, opb.qin), (op.qout, opb.qout)) for k in 1:9) / eps(T)
        @printf("QRES %s %s | qerr %.3g eps identity %s\n", T, label, qerr, O._is_identity3(op.qin) && O._is_identity3(op.qout))
    end
end
