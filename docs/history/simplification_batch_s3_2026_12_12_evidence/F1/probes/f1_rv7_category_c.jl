# numactl --cpunodebind=0 --membind=0 jl-F1 --project=. --threads=4 f1_rv7_category_c.jl (unit F1, 2026-12-12; lead RV-7): a
# map whose exact map is sensitive beyond X_C = 1024 (category C), which the reviewer did not reach with a sextupole. A
# thin crab cavity's kick px += s sin(k z) is bounded by s while its slope in z is s k, so one ulp of z moves px by about
# k |z| ulps of px's scale: at the beam's |z| of 1e-2, k z passes 1024 near 5 THz. Read at 1, 10 and 50 THz (strength
# 1e-3), and a thin RF cavity of strength 1e-2 at 10 and 100 THz (Float64 and Float32, the CPU arm and a synthetic CUDA
# arm equal to it, 400 particles, one turn): the reader's named sentences, violations, the reference's check, and per
# coordinate envX and the CPU arm's distance from exact.
using Octopus, Logging, Printf
const O = Octopus
const TREE = try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "exported tree at $(pkgdir(Octopus))" end
println("# tree $(TREE), threads $(Threads.nthreads())")
same(series) = Dict(t => O._rounding_host(rep) for (t, rep) in series)
# the thin crab cavity (the first try: its kick hardly moves with z, envX 1.2 to 1.5, and at 50 THz the one-sided large
# step of the first census read its genuine reference as narrowed) and a thin RF cavity of strength 1e-2, whose
# pt += s sin(k z + phase) moves with z by s k: at 100 THz k |z| is of order 2e4
cases = [[("crab $(f) Hz", ThinCrabCavitySpec(; frequency=f, strengthX=(1.0e-3, 0.0))) for f in (1.0e12, 1.0e13, 5.0e13)];
         [("rf strength 1e-2 at $(f) Hz", ThinRFCavitySpec(f; voltage=2.75e9, e0=275.0e9, mc2=PMASS_EV, phase=0.3)) for f in (1.0e13, 1.0e14)]]
for T in (Float64, Float32), (label, spec) in cases
    el = O._cross_backend_in_precision(spec, T)
    r = with_logger(() -> O._rounding_read(label, el, T; turns=1, cuda_series=same), NullLogger())
    cells = join((@sprintf("%s d %.3g envX %.3g", row.c, row.d_cpu, row.envX) for row in r.rows), "; ")
    println("$(T) $(label): verified $(r.verified), violations $(length(r.violations)), named $(length(r.named)): $(cells)")
    foreach(v -> println("      NAMED ", v), r.named)
    foreach(v -> println("      RED ", v), r.violations)
    println("      CHECK ", r.reference_check)
end
