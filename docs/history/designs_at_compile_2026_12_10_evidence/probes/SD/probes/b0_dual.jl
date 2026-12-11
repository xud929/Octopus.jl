# Small observation (2): a dual b0 of value 0 -- which arm, and is its derivative right?
# run: jl-SD --project=<tree> b0_dual.jl   (ForwardDiff from the test environment via LOAD_PATH)
using Octopus, ForwardDiff
const O = Octopus
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
cases = (("quadrupole with b0", p -> QuadrupoleSpec(L=0.5, k1=0.3, b0=p, nst=4)),
         ("curved frame h 0.1 with b0", p -> SBendSpec(L=1.0, h=0.1, b0=p, nst=4)),
         ("straight drift with b0", p -> DriftSpec(L=0.5, b0=p)))
for (label, f) in cases, k in (1, 2, 5)
    g(p) = compile_runtime(f(p))(u0...)[k]
    routes = [typeof(compile_runtime(f(q))).parameters[9] for q in (0.0, ForwardDiff.Dual(0.0, 1.0), ForwardDiff.Dual(0.0, -1.0), complex(0.0, 1e-20))]
    dp = ForwardDiff.derivative(g, 0.0)
    dm = -ForwardDiff.partials(g(ForwardDiff.Dual(0.0, -1.0)))[1]
    δ = 1e-7
    fd = (g(δ) - g(-δ)) / (2δ)
    cs = imag(compile_runtime(f(complex(0.0, 1e-20)))(complex.(u0)...)[k]) / 1e-20
    vdiff = ForwardDiff.value(g(ForwardDiff.Dual(0.0, 1.0))) - g(0.0)
    println(rpad(label, 30), " k=", k, " routes=", routes, " dual+ ", dp, " dual- ", dm, " fd ", fd, " cs ", cs, " value diff ", vdiff)
end
# The brief's remedy, the primal's route (the drift) for a dual b0 of value 0: the same compiled
# fields with BEND = false (DES = Nothing on a tree with the design slot).
println("--- the drift arm for the dual (the primal's route):")
for (label, f) in cases, k in (1, 2, 5)
    op = compile_runtime(f(ForwardDiff.Dual(0.0, 1.0)))
    P = collect(typeof(op).parameters); P[9] = false
    fields = [getfield(op, n) for n in fieldnames(typeof(op))]
    if length(P) >= 10
        P[10] = Nothing; fields[end] = nothing
    end
    drift = O.LatticeMagnet{P...}(fields...)
    println(rpad(label, 30), " k=", k, " derivative through the drift arm ", ForwardDiff.partials(drift(u0...)[k])[1])
end
