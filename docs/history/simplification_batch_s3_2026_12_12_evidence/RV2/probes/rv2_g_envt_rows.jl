# rv2_g_envt_rows.jl (reviewer RV2, 2026-12-12): RV2-12's question on the instance set itself: which rows' G verdict
# rests on envT (CPU against CUDA above 32 ulps on a coordinate no declaration bounds, so the bound is 32 envT), and
# how far each sits from its bound. Rows whose label names a misalignment, a pitch, an offset, a patch or a
# translation (the causes that round at a larger intermediate), Float64 and Float32, read by the reader on both arms as
# the suite reads them (N = 400, the row's turns), CUDA active. Per row and coordinate where cc > 32: cc, envT, the
# bound, cc over the bound. Usage: julia --project=. --threads=4 rv2_g_envt_rows.jl
using Octopus, Printf, Logging
const O = Octopus
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
cuda === nothing && error("CUDA not functional: G is not read")
pat = r"pitch|offset|misalign|patch|translat|roll|tilt"i
for T in (Float64, Float32)
    rows = with_logger(() -> O._rounding_instances(T), NullLogger())
    picked = [r for r in rows if occursin(pat, r.label) && r.arms !== :cpu]
    println("# ", T, ": ", length(picked), " of ", length(rows), " rows")
    nrest = 0
    for inst in picked
        r = with_logger(NullLogger()) do
            O._rounding_read(inst.label, inst.element, T; turns=max(inst.turns, 1), arms=inst.arms, cuda=cuda,
                             runtime_label=inst.runtime_label)
        end
        hits = [x for x in r.rows if !isnan(x.cc) && x.cc > 32]
        isempty(hits) && continue
        nrest += 1
        @printf("  %-72s violations %d\n", first(inst.label, 72), length(r.violations))
        for x in hits
            e = isnan(x.envT) ? NaN : x.envT
            b = 32 * max(isnan(e) ? 1.0 : e, 1.0)
            @printf("      t%d %-3s cc %8.1f  envT %8.4g  bound %9.4g  cc/bound %.3f\n", x.t, string(x.c), x.cc, e, b, x.cc / b)
        end
        flush(stdout)
    end
    println("# ", T, ": rows whose G rests on envT somewhere: ", nrest)
end
