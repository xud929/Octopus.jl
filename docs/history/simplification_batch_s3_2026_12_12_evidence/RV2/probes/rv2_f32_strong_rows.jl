# rv2_f32_strong_rows.jl (reviewer RV2, 2026-12-12): every Float32 strong-beam row of the instance set (labels holding
# "strong beam" or a strong-beam line) read by the rounding reader at N particles, every turn up to the row's, both arms
# when CUDA is functional (the GPU a correctness run), as the suite reads it: per row the verdict, the worst px / py of
# either arm from exact in ulps of the element-boundary scale, and that worst over X's bound C_A(P) max(envX, 1) per
# turn (the ratio F6's brief asks to stay below about 0.7 at N = 2000). Usage: julia --project=. --threads=4
# rv2_f32_strong_rows.jl [N=2000] [Float32|Float64]
using Octopus, Printf, Logging
const O = Octopus
N = isempty(ARGS) ? 2000 : parse(Int, ARGS[1])
T = length(ARGS) >= 2 && ARGS[2] == "Float64" ? Float64 : Float32
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
insts = with_logger(() -> O._rounding_instances(T), NullLogger())
rows = [r for r in insts if occursin("strong beam", r.label) || occursin("cuda.jl", r.label) || occursin("composed line", r.label)]
@printf("# %s: %d strong-beam rows of %d, N %d, CUDA %s\n", T, length(rows), length(insts), N, cuda === nothing ? "inactive" : "active")
worst_ratio = 0.0; worst_at = ""
for r in rows
    t0 = time()
    res = with_logger(NullLogger()) do
        O._rounding_read(r.label, r.element, T; turns=max(r.turns, 1), arms=r.arms, cuda=cuda, runtime_label=r.runtime_label, n=N)
    end
    wd = 0.0; ratio = 0.0
    for x in res.rows
        x.c in (:px, :py) || continue
        d = max(isnan(x.d_cpu) ? 0.0 : x.d_cpu, isnan(x.d_cuda) ? 0.0 : x.d_cuda)
        wd = max(wd, d)
        # X is lazy: envX is formed only where d exceeds C_A; elsewhere max(envX, 1) >= 1, so d / C_A bounds the ratio
        ratio = max(ratio, d / (x.C_A * (isnan(x.envX) ? 1.0 : max(x.envX, 1.0))))
    end
    if ratio > worst_ratio
        global worst_ratio = ratio; global worst_at = r.label
    end
    @printf("  %-72s %s verified %-5s violations %d declared %-5s worst px/py %8.2f ulps, X ratio at most %s (%.0f s)\n", r.label, T,
            res.verified, length(res.violations), res.declared !== nothing, wd, ratio == 0 ? "not formed" : @sprintf("%.3f", ratio), time() - t0)
    foreach(v -> println("      RED ", first(v, 300)), res.violations)
    flush(stdout)
end
@printf("# worst X ratio %.3f at %s\n", worst_ratio, worst_at)
