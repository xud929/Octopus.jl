# DK: device cost of the composed drift-kick body against the plain one (the same fields, BEND = false): track! of
# 1e6 particles, 10 turns per timed call, best of 5, CUDA (RTX 4500 Ada, shared: indicative), Float64 and Float32.
using Octopus; const O = Octopus
import CUDA
plain(op) = (P = typeof(op).parameters;
             O.LatticeMagnet{P[1],P[2],P[3],P[4],P[5],P[6],P[7],P[8],false}((getfield(op, f) for f in fieldnames(typeof(op)))...))
const N = 1_000_000
for T in (Float64, Float32)
    base = O._contract_default_initial_rep(N, T)
    for (label, spec) in (("angle 0.1, nst 4, order 2", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, bend_fringe=false)),
                          ("angle 0.1, nst 4, order 4", SBendSpec(L=1.0, angle=0.1, nst=4, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
                          ("combined k1 0.3, nst 4", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, bend_model=:drift_kick, bend_fringe=false)))
        op = compile_runtime(O._cross_backend_in_precision(spec, T)); pl = plain(op)
        t = Dict{String,Float64}()
        for (name, e) in (("composed", op), ("plain", pl))
            rep = O._contract_rep_for_backend(base, CUDABackend)
            track!(rep, (e,), 1; policy=CUDAExecutionPolicy()); CUDA.synchronize()
            t[name] = minimum(begin
                CUDA.synchronize(); t0 = time_ns(); track!(rep, (e,), 10; policy=CUDAExecutionPolicy()); CUDA.synchronize()
                (time_ns() - t0) / 1e9
            end for _ in 1:5)
            rep = nothing; GC.gc(); CUDA.reclaim()
        end
        println(rpad(string(T), 8), rpad(label, 28), "composed ", round(t["composed"] / (10N) * 1e12; digits=1), " ps, plain ",
                round(t["plain"] / (10N) * 1e12; digits=1), " ps per particle-pass")
    end
end
