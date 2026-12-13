using Octopus, Logging, Printf
const O = Octopus
for T in (Float64, Float32), (L, k1) in ((2.0, 2.5), (2.5, 2.5), (1.5, 2.5), (2.0, 2.0))
    el = O._cross_backend_in_precision(QuadrupoleSpec(L=L, k1=k1, nst=8, integrator_order=4), T)
    turns = O._rounding_survival_turns(el)
    for N in (400, 2000)
        rd = with_logger(NullLogger()) do
            O._rounding_read("q", el, T; turns=max(turns, 1), arms=:cpu, n=N)
        end
        v = O._rounding_verdict(rd; row_turns=turns)
        w = maximum(r.d_cpu / (r.C_A * max(isnan(r.envX) ? 1.0 : r.envX, 1.0)) for r in rd.rows if r.c == :px)
        @printf("%s quad L %g k1 %g nst 8 o4 unshifted, N %d, %d turns: %s px worst ratio %.3f %s\n", T, L, k1, N, turns, v.green ? "green" : "RED", w, join((first(x, 150) for x in v.reasons), " | "))
    end
end
