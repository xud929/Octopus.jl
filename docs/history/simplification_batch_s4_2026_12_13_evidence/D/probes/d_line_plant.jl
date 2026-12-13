# numactl --cpunodebind=1 --membind=1 jl-D --project=<tree> --threads=4 d_line_plant.jl (unit D, 2026-12-13; the session
# reviewer's line lead): a FODO cell of pitched, offset quadrupoles (0.5 m, k1 +-0.36, x_pitch p, x_offset 20 um, 1 m
# drifts), Float64, 400 particles, 3 turns, the reader's CUDA arm the CPU arm's series with px moved k ulps of its scale:
# per p and k, whether G reads the line NOT JUDGED, and whether it catches the plant.
using Octopus, Logging
const O = Octopus
T = Float64
base = O._contract_default_initial_rep(400, T)
function planted(C1, k)
    out = Dict{Int,Any}()
    for (t, rep) in C1
        r = O._rounding_host(rep)
        a = O.coordinate_arrays(r)[2]
        q = eps(max(O._rounding_maxabs(base)[2], O._rounding_maxabs(rep)[2]))
        for i in eachindex(a)
            isfinite(a[i]) && (a[i] += (isodd(i) ? 1 : -1) * k * q)
        end
        out[t] = r
    end
    return out
end
fodo(p) = Tuple(O._cross_backend_in_precision(s, T) for s in
                (QuadrupoleSpec(L=0.5, k1=0.36, nst=2, x_pitch=p, x_offset=2.0e-5), DriftSpec(L=1.0),
                 QuadrupoleSpec(L=0.5, k1=-0.36, nst=2, x_pitch=p, x_offset=2.0e-5), DriftSpec(L=1.0)))
println("# tree at ", pkgdir(Octopus))
for p in (0.0, 1.0e-5, 1.0e-4, 1.0e-3), k in (0, 256, 4096, 8192)
    r = with_logger(NullLogger()) do
        O._rounding_read("FODO pitched $(p), planted px $(k)", fodo(p), T; turns=3, cuda_series=C1 -> planted(C1, k))
    end
    nj = any(n -> occursin("G NOT JUDGED", n), r.named)
    caught = any(v -> occursin("CPU against CUDA px", v), r.violations)
    println("p ", p, " k ", k, ": members ", length(r.members), ", G ", nj ? "NOT JUDGED" : "judged", ", plant ", caught ? "CAUGHT" : "not caught")
end
