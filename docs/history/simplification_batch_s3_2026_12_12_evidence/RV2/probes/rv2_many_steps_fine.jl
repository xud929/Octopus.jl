# rv2_many_steps_fine.jl (reviewer RV2, 2026-12-12): unit F2's own many-steps magnet ("dk body h 0.1 K0 h", a 1 m
# drift-kick body of 0.1 rad, order 4, Float64; F2 scanned nst 8, 16, 24, 32, 40, 48, 64 and put the edge at 64) read
# between its two last scan points, nst 50 to 62 by 2, undeclared on F2's tree: the worst reading as a fraction of its
# bound C_A(t) max(envX, 1), red or green (CPU arm, N = 2000, 3 turns).
# Usage: julia --project=<tree> --threads=4 rv2_many_steps_fine.jl [N=2000]
using Octopus, Printf, Logging
const O = Octopus
const T = Float64
const N = isempty(ARGS) ? 2000 : parse(Int, ARGS[1])
println("# N = ", N)
for n in 50:2:62
    s = SBendSpec(L=1.0, angle=0.1, nst=n, integrator_order=4, bend_model=:drift_kick)
    el = O._cross_backend_in_precision(s, T)
    t0 = time()
    r = with_logger(NullLogger()) do
        O._rounding_read("dk body h 0.1 K0 h nst $(n) o4", el, T; turns=3, arms=:cpu, n=N)
    end
    ratio = maximum((isnan(x.d_cpu) ? 0.0 : x.d_cpu / (x.C_A * (isnan(x.envX) ? 1.0 : max(x.envX, 1.0)))) for x in r.rows)
    j = argmax([x.d_cpu for x in r.rows]); w = r.rows[j]
    @printf("  nst %d: declared %-5s violations %d | worst %7.2f ulps (%s, t%d), largest fraction of its bound %.3f (%.0f s)\n",
            n, r.declared !== nothing, length(r.violations), w.d_cpu, w.c, w.t, ratio, time() - t0)
    flush(stdout)
end
