# rv2_survival_gate.jl (reviewer RV2, 2026-12-12): every lattice-magnet declaration is gated on survival at 3 turns
# (`_lattice_survives_declared(op) = _lattice_survives(op, 3) <= _LATTICE_SURVIVAL_THRESHOLD`,
# src/elements/lattice_magnets.jl), while an instance's turns are derived as the largest count up to 3 it survives
# (`_rounding_survival_turns`) and the reader judges those turns. A magnet surviving 2 turns therefore has no declaration
# at the turns it is read. On a magnet rv2_guard_edges2.jl found red at t2 (an `:exact` sbend, L 3, angle 0.3, k1 1,
# nst 48, order 4, Float64): its survival quantity per turn, its derived turns, its declaration as built, then the same
# with the gate bypassed (`@eval` of `_lattice_survives_declared` returning true), the reader at its derived turns both
# ways (CPU arm, N = 2000). Usage: julia --project=<tree> --threads=4 rv2_survival_gate.jl
using Octopus, Printf, Logging
const O = Octopus
const T = Float64
s = SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=48, integrator_order=4)
el = O._cross_backend_in_precision(s, T)
op = compile_runtime(el)
println("# _lattice_survives at turns 1, 2, 3: ", join([@sprintf("%.4g", O._lattice_survives(op, t)) for t in 1:3], ", "),
        "; threshold ", O._LATTICE_SURVIVAL_THRESHOLD)
turns = O._rounding_survival_turns(el)
println("# derived turns (`_rounding_survival_turns`): ", turns)
d = O._declared_class(op)
println("# declared as built: ", d === nothing ? "nothing" : first(d.regime, 200))
t0 = time()
r = with_logger(() -> O._rounding_read("survival-gated, as built", el, T; turns=turns, arms=:cpu, n=2000), NullLogger())
@printf("# reader at %d turns, as built: declared %s, violations %d (%.0f s)\n", turns, r.declared !== nothing, length(r.violations), time() - t0)
foreach(v -> println("    RED ", first(v, 260)), r.violations)
flush(stdout)
@eval O _lattice_survives_declared(op::LatticeMagnet) = true
d2 = Base.invokelatest(O._declared_class, op)
println("# declared with the gate bypassed: ", d2 === nothing ? "nothing" : first(d2.regime, 200))
t0 = time()
r2 = Base.invokelatest(() -> with_logger(() -> O._rounding_read("survival gate bypassed", el, T; turns=turns, arms=:cpu, n=2000), NullLogger()))
@printf("# reader at %d turns, gate bypassed: declared %s, violations %d (%.0f s)\n", turns, r2.declared !== nothing, length(r2.violations), time() - t0)
r2.declared === nothing || println("    declared: ", first(r2.declared.regime, 200))
foreach(v -> println("    RED ", first(v, 260)), r2.violations)
for row in r2.rows
    row.c in (:x, :px) && @printf("    t%d %-3s %8.2f ulps of its scale\n", row.t, string(row.c), row.d_cpu)
end
