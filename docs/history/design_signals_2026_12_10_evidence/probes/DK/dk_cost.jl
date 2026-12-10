# DK: per-particle CPU cost of the composed drift-kick body against the plain one (the same fields, BEND = false),
# one thread, 100000 particles of the point's beam, best of 5; Float64.
using Octopus; const O = Octopus
plain(op) = (P = typeof(op).parameters;
             O.LatticeMagnet{P[1],P[2],P[3],P[4],P[5],P[6],P[7],P[8],false}((getfield(op, f) for f in fieldnames(typeof(op)))...))
const N = 100_000
const base = O._contract_default_initial_rep(N, Float64)
const arr = Tuple(coordinate_arrays(base))
function run!(op, out)
    @inbounds for i in 1:N
        out[i] = op(arr[1][i], arr[2][i], arr[3][i], arr[4][i], arr[5][i], arr[6][i])[2]
    end
    out
end
for (label, spec) in (("angle 0.1, nst 4, order 2", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, bend_fringe=false)),
                      ("angle 0.1, nst 1, order 2", SBendSpec(L=1.0, angle=0.1, nst=1, bend_model=:drift_kick, bend_fringe=false)),
                      ("angle 0.1, nst 4, order 4", SBendSpec(L=1.0, angle=0.1, nst=4, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
                      ("combined k1 0.3, nst 4", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, bend_model=:drift_kick, bend_fringe=false)))
    op = compile_runtime(spec); pl = plain(op); out = zeros(N)
    run!(op, out); run!(pl, out)
    tn = minimum(@elapsed(run!(op, out)) for _ in 1:5); tp = minimum(@elapsed(run!(pl, out)) for _ in 1:5)
    println(rpad(label, 28), "composed ", round(tn / N * 1e9; digits=1), " ns, plain ", round(tp / N * 1e9; digits=1), " ns per particle")
end
