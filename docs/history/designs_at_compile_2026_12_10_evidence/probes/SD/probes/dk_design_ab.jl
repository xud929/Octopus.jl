# A/B of the drift-kick design's formation (plan step 9d unit SD): the same compiled element with its
# stored design replaced by (v0) the kernel-form design in T (the base's per-particle design), (v1) the
# 256-bit design of `_dk_design`'s exact-length step, (v2) the 256-bit design run through the kernel's
# rounded drift angles; one pass and three turns of the contract's beam against the 256-bit element.
using Octopus
const O = Octopus
with_design(op, des) = begin
    P = typeof(op).parameters
    O.LatticeMagnet{P[1:9]...,typeof(des)}((getfield(op, f) for f in fieldnames(typeof(op)) if f !== :design)..., des)
end
function v1(op::O.LatticeMagnet{M,T}) where {M,T}
    K0 = O._dk_dipole(op.kn, op.psi); hstep = op.L / op.nst
    O._formed_design(T, (X, a...) -> O._dk_design(X, a..., Val(typeof(op).parameters[4])), (op.h, K0, hstep))
end
v0(op::O.LatticeMagnet{M,T}) where {M,T} = O._dk_design(O._KernelForms(), op.h, O._dk_dipole(op.kn, op.psi), op.L / op.nst, Val(typeof(op).parameters[4]))
for (label, spec) in (("DK nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, bend_model=:drift_kick, bend_fringe=false)),
                      ("DK h 0.1 b0 0.12", SBendSpec(L=1.0, h=0.1, b0=0.12, nst=4, bend_model=:drift_kick, bend_fringe=false)),
                      ("DK order 4 nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
                      ("FXR k1 0.3 nst 3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick))),
    T in (Float64, Float32)
    specT = O._cross_backend_in_precision(spec, T)
    op = compile_runtime(specT)
    base = O._contract_default_initial_rep(400, T)
    for turns in (1, 3)
        ref = setprecision(BigFloat, 256) do
            opB = compile_runtime(O._cross_backend_in_precision(specT, BigFloat))
            rb = Phase6DRep((BigFloat.(a) for a in coordinate_arrays(base))...)
            track!(rb, (opB,), turns; policy=CPUThreadsExecutionPolicy(threads=1))
            coordinate_arrays(rb)
        end
        res = map((("v0", v0(op)), ("v1", v1(op)), ("v2 stored", op.design))) do (name, des)
            r = deepcopy(base)
            track!(r, (with_design(op, des),), turns; policy=CPUThreadsExecutionPolicy())
            a = coordinate_arrays(r)
            u = [begin scale = maximum(abs, ref[k]); Float64(maximum(abs.(BigFloat.(a[k]) .- ref[k])) / BigFloat(eps(T(scale)))) end for k in 1:5]
            name * " " * join(round.(u; sigdigits=3), "/")
        end
        println(rpad(label, 18), " ", T, " turns ", turns, ": ", join(res, "   "))
    end
end
