# rv2_guard_edges_n.jl (reviewer RV2, 2026-12-12): RV2-9's red instances (rv2_guard_edges.jl and rv2_guard_edges2.jl,
# read at N = 2000 on F2's tree) re-read at a given N (the suite's 400 by default) on the tree given: declared or not,
# violations, the worst reading as a fraction of its bound C_A(t) max(envX, 1) (the declared bound where declared).
# CPU arm, 3 turns. Usage: julia --project=<tree> --threads=4 rv2_guard_edges_n.jl [N=400]
using Octopus, Printf, Logging
const O = Octopus
N = isempty(ARGS) ? 400 : parse(Int, ARGS[1])
near_round(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
    sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)))
specs = Any[
    ("pitch 9.9e-5: quadrupole L 3 k1 0.5, x and y pitch", QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=0.7e-4, y_pitch=0.7e-4), (Float64,)),
    ("pitch 5e-5: sextupole L 2 k2 6, x_pitch", SextupoleSpec(L=2.0, k2=6.0, nst=4, x_pitch=0.5e-4), (Float64,)),
    ("near round eta 0.085", near_round(0.085), (Float64,)),
    ("offset 0.45 mm: octupole L 0.5 k3 300", OctupoleSpec(L=0.5, k3=300.0, nst=4, x_offset=0.45e-3, y_offset=0.45e-3), (Float32,)),
    ("skew: dk body L 1 angle 0.3 k1s 0.025, nst 3, o4", SBendSpec(L=1.0, angle=0.3, k1s=0.025, nst=3, integrator_order=4, bend_model=:drift_kick), (Float64, Float32)),
]
println("# N = ", N)
for (label, s, Ts) in specs, T in Ts
    el = O._cross_backend_in_precision(s, T)
    r = with_logger(NullLogger()) do
        O._rounding_read(label, el, T; turns=3, arms=:cpu, n=N)
    end
    ratio = maximum((isnan(x.d_cpu) ? 0.0 : x.d_cpu / (x.C_A * (isnan(x.envX) ? 1.0 : max(x.envX, 1.0)))) for x in r.rows)
    j = argmax([isnan(x.d_cpu) ? 0.0 : x.d_cpu for x in r.rows]); w = r.rows[j]
    @printf("  %-8s %-56s declared %-5s violations %d | worst %8.2f ulps (%s, t%d), largest fraction of C_A max(envX, 1) %.3f\n",
            string(T), label, r.declared !== nothing, length(r.violations), w.d_cpu, w.c, w.t, ratio)
    flush(stdout)
end
