# numactl --cpunodebind=0 --membind=0 jl-F1 --project=<tree> --threads=4 f1_round_series.jl (unit F1, 2026-12-12; a neighbour
# of lead RV-2, reported, not fixed): does a 256-bit reference reach a series truncated at Float64 accuracy? The round
# strong beam's response (`_cuda_gaussian_beambeam_kick_response_principal`, eta == 0, src/track/strong_beam_track.jl)
# reads `m1` of `_near_round_moments_0_6(q)` (src/elements/strong_beam.jl), whose series for q <= 2 stops at 25 terms
# ("Float64 needs twenty-five"; a BigFloat q takes the Float64 count). A truncated series is smooth, so the per-coordinate
# nudge cannot see it (it answers both steps linearly). Here: (1) the method counts its BigFloat calls on the set's round
# strong-beam rows inside their 256-bit reference runs; (2) at the q it was called with, the truncated m1 against the
# closed form in 1024 bits (m0 = -expm1(-q)/q, m1 = (m0 - exp(-q))/q), the largest relative error.
using Octopus, Logging, Printf
const O = Octopus
const TREE = try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "exported tree at $(pkgdir(Octopus))" end
println("# tree $(TREE), threads $(Threads.nthreads())")
const QS = BigFloat[]
const LK = ReentrantLock()
@eval O function _near_round_moments_0_6(q::BigFloat)
    lock(() -> push!(Main.QS, q), Main.LK)
    return invoke(_near_round_moments_0_6, Tuple{Real}, q)
end
T = Float64
rows = Logging.with_logger(() -> O._rounding_instances(T; labels=["strong beam chromatic", "strong beam exact",
    "strong beam chromatic, 3 slices", "a round strong beam between drifts (cuda.jl sub-line)", "class point: gaussian_strong_beam"]), NullLogger())
for row in rows
    empty!(QS)
    O._with_exact_reference(T) do
        setprecision(BigFloat, 256) do
            big = O._cross_backend_exact_reference(row.element, T; label=row.runtime_label)
            Base.invokelatest(O._rounding_reference_series, big, O._contract_default_initial_rep(400, T), max(row.turns, 1))
        end
    end
    small = [q for q in QS if q <= 2]
    worst = 0.0
    for q in small
        m1 = setprecision(BigFloat, 256) do
            invoke(O._near_round_moments_0_6, Tuple{Real}, q)[2]
        end
        exact = setprecision(BigFloat, 1024) do
            qq = BigFloat(q)
            m0 = -expm1(-qq) / qq
            (m0 - exp(-qq)) / qq
        end
        worst = max(worst, Float64(abs(m1 - exact) / abs(exact)))
    end
    @printf("%-60s BigFloat calls %6d, q <= 2 in %6d, the truncated m1's largest relative error %.3g (2^%.1f)\n",
            row.label, length(QS), length(small), worst, worst > 0 ? log2(worst) : -Inf)
end
