# rv2_pitch_g.jl (reviewer RV2, 2026-12-12): unit F2's finding (3) (its report: "G fails inside the pitched frame", a
# 0.25 m sextupole pitched 10 mrad, CPU against CUDA 757 / 1250 ulps at turns 1 / 2 with envT 0; F2's own record:
# `result/.../F2/base/scan_rest_Float64_n400.out`, on the base at N = 400; the same instance reads green at N = 2000
# and in Float32). G is CPU against CUDA within 32 max(envT, 1), envT the CPU's own response to inputs moved one ulp.
# Per N (400, 2000) and precision, the instance read by the reader on both arms (CUDA when functional), per turn and
# coordinate: cc (CPU against CUDA), envT, G's bound, the verdict; then the same at N = 400 for pitches 3, 5, 7 mrad.
# Usage: julia --project=. --threads=4 rv2_pitch_g.jl
using Octopus, Printf, Logging
const O = Octopus
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
println("# CUDA ", cuda === nothing ? "not functional" : "active")
function show(T, N, p; coords=(:x, :px))
    el = O._cross_backend_in_precision(SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p), T)
    r = with_logger(NullLogger()) do
        O._rounding_read("sextupole L 0.25 x_pitch $(p)", el, T; turns=3, arms=:both, n=N, cuda=cuda)
    end
    @printf("%-8s N %-5d pitch %-6s violations %d\n", string(T), N, p, length(r.violations))
    for row in r.rows
        row.c in coords || continue
        @printf("    t%d %-3s cc %8.1f ulps  envT %10.4g  G bound 32 max(envT, 1) = %10.4g  %s\n", row.t, string(row.c), row.cc,
                row.envT, 32 * max(isnan(row.envT) ? 1.0 : row.envT, 1.0), row.cc > 32 * max(isnan(row.envT) ? 1.0 : row.envT, 1.0) ? "OVER" : "")
    end
    foreach(v -> println("    RED ", first(v, 220)), r.violations)
    flush(stdout)
end
for T in (Float64, Float32), N in (400, 2000)
    show(T, N, 0.01)
end
for p in (0.003, 0.005, 0.007)
    show(Float64, 400, p)
end
