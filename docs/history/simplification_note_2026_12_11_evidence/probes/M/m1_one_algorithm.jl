# M1 (c): "one algorithm on both backends" read directly (tree 634d7d3): the CPU arm run with the device's N = 32
# Weideman form (the probe's Faddeeva switch) against the CUDA arm, CPU-CUDA in ulps of scale by
# `_cross_backend_agreement` (the class's own quantity), beside the CPU-CUDA of Octopus as it stands (two algorithms),
# on the strong-beam instances whose kick reaches the Faddeeva function, both precisions, N = 2000, the class's turns.
include(joinpath(@__DIR__, "m_common.jl"))
install_faddeeva_switch()
const MN = parse(Int, get(ENV, "M_N", "2000"))
labels = ["strong beam elliptic", "strong beam elliptic chromatic", "strong beam elliptic exact", "new example: gaussian_strong_beam",
          "new example: thin_strong_beam", "strong beam round at IP, alpha (F-118)", "strong beam round at IP, beta (F-118)",
          "strong beam round at IP, x-py (F-118)", "strong beam near round, eta 0.002", "strong beam near round at the 0.01 eta edge",
          "strong beam near round beyond the 0.01 eta edge", "strong beam near round, eta 3e-4 (the series blend)",
          "an elliptic strong beam between drifts, misaligned (cuda.jl sub-line)", "two strong beams in one misaligned line (cuda.jl attribution)",
          "elliptic strong beam at x_offset 1 cm"]
insts = [i for i in all_instances() if i.label in labels]
for inst in insts, T in PRECISIONS
    base = O._contract_default_initial_rep(MN, T)
    el = inst.build(T)
    cls = O._tracked_rounding_class(el); ct = cls.turns
    g = with_gpu_lock(() -> tracked(el, GPU, base, ct))
    FADDEEVA_MODE[] = :erfcx; c = tracked(el, CPU, base, ct)
    FADDEEVA_MODE[] = :weideman; cw = tracked(el, CPU, base, ct)
    FADDEEVA_MODE[] = :erfcx
    two = cc_ulps(O._cross_backend_agreement(c, g)); one = cc_ulps(O._cross_backend_agreement(cw, g))
    println(@sprintf("ROW | %-72s | %s | t=%d | bound %s | CPU-CUDA as it stands (erfcx / Weideman) %s | CPU-CUDA with Weideman on both %s",
                     inst.label, T, ct, something(O._cross_backend_bound(cls, T), "-"), nt_text(two), nt_text(one)))
    flush(stdout)
end
println("M1 one-algorithm DONE")
