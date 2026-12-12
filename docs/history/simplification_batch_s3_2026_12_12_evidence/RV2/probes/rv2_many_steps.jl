# rv2_many_steps.jl (reviewer RV2, 2026-12-12): unit F2's many-steps edge (2818aee / 1782a0b: a curved body with kicks
# declared from nst 64 in Float64, 24 in Float32; F2's scan on the 1 m, 0.1 rad drift-kick body: A up to nst 48, at
# most 0.89 of C_A max(envX, 1), B at 64) read on stronger drift-kick bodies that survive 3 turns, just under the edge
# (Float64 nst 40 to 56, Float32 nst 16 and 20), undeclared on F2's tree, so X judges them: per magnet the survival
# quantity at 3 turns, declared or not, the worst reading over 3 turns as a fraction of its bound C_A(t) max(envX, 1),
# red or green (CPU arm, N = 2000). Usage: julia --project=<tree> --threads=4 rv2_many_steps.jl
using Octopus, Printf, Logging
const O = Octopus
mags = Any[]
for (L, a, kw) in ((1.0, 0.1, (;)), (2.0, 0.2, (k2=5.0,)), (2.0, 0.2, (k2=10.0,)), (2.0, 0.4, (k1=0.5,)), (3.0, 0.3, (k1=0.2,)))
    for n in (40, 48, 56)
        push!(mags, (Float64, "dk L $(L) angle $(a) $(kw) nst $(n) o4", SBendSpec(; L=L, angle=a, nst=n, integrator_order=4, bend_model=:drift_kick, kw...)))
    end
    for n in (16, 20)
        push!(mags, (Float32, "dk L $(L) angle $(a) $(kw) nst $(n) o4", SBendSpec(; L=L, angle=a, nst=n, integrator_order=4, bend_model=:drift_kick, kw...)))
    end
end
for (T, label, s) in mags
    el = O._cross_backend_in_precision(s, T)
    op = compile_runtime(el)
    surv = O._lattice_survives(op, 3)
    if surv > O._LATTICE_SURVIVAL_THRESHOLD
        @printf("  %-8s %-52s survival %.3g at 3 turns: dies, skipped\n", string(T), label, surv); continue
    end
    t0 = time()
    r = with_logger(NullLogger()) do
        O._rounding_read(label, el, T; turns=3, arms=:cpu, n=2000)
    end
    # envX is lazy (NaN where the reader did not need it: the reading within C_A alone), so its floor 1 stands there
    ratio = maximum((isnan(x.d_cpu) ? 0.0 : x.d_cpu / (x.C_A * (isnan(x.envX) ? 1.0 : max(x.envX, 1.0)))) for x in r.rows)
    j = argmax([x.d_cpu for x in r.rows]); w = r.rows[j]
    @printf("  %-8s %-52s survival %.3g, declared %-5s violations %d | worst %7.2f ulps (%s, t%d), largest fraction of its bound %.3f (%.0f s)\n",
            string(T), label, surv, r.declared !== nothing, length(r.violations), w.d_cpu, w.c, w.t, ratio, time() - t0)
    foreach(v -> println("      RED ", first(v, 240)), r.violations)
    flush(stdout)
end
