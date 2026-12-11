# R1 probe: the warm compile cost of whole lines (the route a knob change, a with_overrides derivation or a
# ReferenceRamp's recompile route pays per recompile), base vs new: the combined-function arc (32 bends of
# 192 elements) in both bend models and precisions; one exact bend under ForwardDiff (gradient of a cell
# objective, every call recompiles with a dual design); the minimum of 5 warm compiles.
using Octopus, ForwardDiff
const O = Octopus
ang = 2pi / 32
function arc(bm)
    QF = QuadrupoleSpec(L=0.5, k1=0.9, nst=4, integrator_order=4)
    QD = QuadrupoleSpec(L=0.5, k1=-0.9, nst=4, integrator_order=4)
    S = SextupoleSpec(L=0.2, k2=2.0, nst=2, integrator_order=4)
    B = SBendSpec(L=2.0, angle=ang, k1=-0.05, k2=0.3, nst=4, integrator_order=4, e1=ang / 2, e2=ang / 2,
                  fint1=0.5, fint2=0.5, hgap1=0.02, hgap2=0.02, bend_model=bm)
    D = DriftSpec(L=0.4)
    BeamLine("ARC", [BeamLine("CELL", QF, D, S, D, B, D, QD, D, S, D, B, D) for _ in 1:16]...)
end
for bm in (:exact, :drift_kick), T in (Float64, Float32)
    line = O._cross_backend_in_precision(arc(bm), T)
    ts = Float64[]
    for _ in 1:6
        push!(ts, @elapsed [compile_runtime(e) for e in line])
    end
    println("COMPILE arc ", bm, " ", T, " warm min ", minimum(ts[2:end]), " s (192 elements, 32 bends)")
end
u = [1.0e-3, 1.0e-4, -0.5e-3, 2.0e-4, 0.0, 1.0e-3]
obj(p) = begin
    line = (QuadrupoleSpec(L=0.4, k1=p[1], nst=4), DriftSpec(L=0.6),
            SBendSpec(L=1.1, h=p[2], b0=p[2], k1=0.3, e1=0.05, e2=0.05, nst=4, integrator_order=4), DriftSpec(L=0.6))
    o = foldl((c, e) -> compile_runtime(e)(c...), line; init=Tuple(eltype(p).(u)))
    o[1]^2 + o[3]^2
end
p0 = [1.7, 0.18]
ForwardDiff.gradient(obj, p0); ForwardDiff.hessian(obj, p0)
tg = minimum(@elapsed(ForwardDiff.gradient(obj, p0)) for _ in 1:5)
th = minimum(@elapsed(ForwardDiff.hessian(obj, p0)) for _ in 1:5)
tf = minimum(@elapsed(obj(p0)) for _ in 1:5)
println("DUAL cell objective: plain ", tf, " s, gradient ", tg, " s, hessian ", th, " s")
