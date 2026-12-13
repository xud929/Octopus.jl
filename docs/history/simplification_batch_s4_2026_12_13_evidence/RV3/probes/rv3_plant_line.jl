# rv3_plant_line.jl (reviewer RV3, 2026-12-13): a planted CPU-against-CUDA defect on a LINE holding pitched magnets (a
# FODO cell, its two quadrupoles pitched p and offset 20 um, two drifts): the reader's "CUDA arm" the CPU arm's own series
# with every particle's px moved by k ulps of its scale (`_rounding_read(...; cuda_series=...)`, N = 400). A line holding
# a member whose declared class bounds CPU against CUDA in T has G NOT JUDGED (the reader's member rule): per pitch and k,
# whether G judged the line and whether it read the planted defect red. Usage: julia --project=. --threads=4
# rv3_plant_line.jl <Float64|Float32>
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
P(s) = O._cross_backend_in_precision(s, T)
println("# ", T, ", tree ", (try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end))
base = O._contract_default_initial_rep(400, T)
function planted(C1, k)
    out = Dict{Int,Any}()
    for (t, rep) in C1
        r = O._rounding_host(rep)
        a = O.coordinate_arrays(r)[2]
        q = eps(T(max(O._rounding_maxabs(base)[2], O._rounding_maxabs(rep)[2])))
        for i in eachindex(a)
            isfinite(a[i]) && (a[i] += (isodd(i) ? 1 : -1) * T(k) * q)
        end
        out[t] = r
    end
    return out
end
q(k1, p) = QuadrupoleSpec(L=0.5, k1=k1, nst=2, x_pitch=p, y_offset=2.0e-5)
for p in (0.0, 1.0e-5, 1.0e-4, 1.0e-3), k in (0, 256, 4096)
    line = map(P, (q(0.36, p), DriftSpec(L=1.0), q(-0.36, -p), DriftSpec(L=1.0)))
    r = with_logger(NullLogger()) do
        O._rounding_read("FODO pitched $(p)", line, T; turns=3, n=400, cuda_series=C1 -> planted(C1, k))
    end
    notj = [x for x in r.named if occursin("G NOT JUDGED", x)]
    red = any(v -> occursin("CPU against CUDA px", v), r.violations)
    @printf("  pitch %-7g k %5d: G %s, planted px read %s%s\n", p, k, isempty(notj) ? "judged" : "NOT JUDGED", red ? "RED" : "green",
            isempty(notj) ? "" : "  (" * first(first(notj), 160) * ")")
    flush(stdout)
end
