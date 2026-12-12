# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 rv_branches.jl (reviewer RV, 2026-12-12): the reader's
# suppressing branches that no instance of the set reaches (lead RV-7), each driven once on the CPU arm, 400 particles,
# Float64: (a) a declared instance read above its declared turns (the quarter-turn bend at 4 turns); (b) a beam no
# particle of which survives (an aperture of 1 nm); (c) a declared no-route reason (`_no_exact_route` given a method for
# an octupole by `@eval` in this process only); (d) category C: a thin sextupole and a drift repeated, strengths scanned
# until envX passes X_C = 1024 or the beam dies. Each read prints its NAMED and RED sentences.
using Octopus, Logging, Printf
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)), threads $(Threads.nthreads())")
function readit(label, el; turns, kw...)
    r = with_logger(NullLogger()) do
        O._rounding_read(label, el, Float64; turns=turns, arms=:cpu, n=400, kw...)
    end
    @printf("%s: verified %s, %d violations, %d named, %d notes, alive %s\n", label, r.verified, length(r.violations),
            length(r.named), length(r.notes), string(sort!(collect(r.alive))))
    foreach(v -> println("      NAMED ", first(v, 300)), r.named)
    foreach(v -> println("      RED ", first(v, 300)), r.violations)
    return r
end
# (a)
readit("(a) the quarter-turn bend (F-162) at 4 turns", SBendSpec(L=1.0, h=2.5, b0=2.5); turns=4)
# (b)
readit("(b) an aperture of 1 nm", (DriftSpec(L=0.1), ApertureSpec(shape=:rectangle, x_limit=1.0e-9, y_limit=1.0e-9)); turns=2)
# (c)
@eval O _no_exact_route(::ElementSpec{:octupole}) = "a test reason (reviewer RV's probe)"
Base.invokelatest(readit, "(c) an octupole whose kind declares no route", OctupoleSpec(L=0.2, k3=10.0); turns=1)
# (d)
for k2l in (1.0e3, 1.0e4, 3.0e4, 1.0e5)
    r = readit(@sprintf("(d) thin sextupole k2l %.0e then a 1 m drift, 3 turns", k2l), (ThinSextupoleSpec(k2l=k2l), DriftSpec(L=1.0)); turns=3)
    envx = maximum(row -> isnan(row.envX) ? 0.0 : row.envX, r.rows; init=0.0)
    worst = maximum(row -> isnan(row.d_cpu) ? 0.0 : row.d_cpu, r.rows; init=0.0)
    @printf("      largest envX %.3g, largest CPU distance %.3g ulps\n", envx, worst)
end
