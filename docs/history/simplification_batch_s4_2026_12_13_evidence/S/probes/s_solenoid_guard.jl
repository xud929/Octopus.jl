# s_solenoid_guard.jl (unit S, 2026-12-13): which declaration each solenoid instance reaches on this tree (the
# declarations' testset's `declared_of`: the regimes of `_rounding_declared_members` on the compiled ops), in both
# precisions: F2's multipole magnet inside the pi band (the declaration's new beyond row) and the todo row's literal
# spelling of it, the set's two multipole
# rows, and the plain witness rows. Usage: julia --project=. s_solenoid_guard.jl
using Octopus
const O = Octopus
rows = (("F2's magnet at 3.14 rad per body step: L 0.8, ks 31.4, kn (0, 0.2), nst 2 (the beyond row)", SolenoidSpec(L=0.8, ks=31.4, kn=(0.0, 0.2), nst=2)),
        ("the todo row's literal: L 0.8, ks 15.7, kn (0, 0.2), nst 2 (1.57 rad per body step)", SolenoidSpec(L=0.8, ks=15.7, kn=(0.0, 0.2), nst=2)),
        ("the set's \"solenoid kn\" (0.03 rad per body step)", SolenoidSpec(L=0.8, ks=0.3, kn=(0.0, 0.2), nst=2)),
        ("the set's \"solenoid kn, 1.1 rad per body step\"", SolenoidSpec(L=0.8, ks=11.0, kn=(0.0, 0.2), nst=2)),
        ("plain: L 2, ks 3.14 (3.14 rad per step)", SolenoidSpec(L=2.0, ks=3.14)),
        ("plain: L 2, ks 3.3 (3.3 rad per step)", SolenoidSpec(L=2.0, ks=3.3)))
for T in (Float64, Float32), (label, spec) in rows
    ops = O._rounding_compiled_ops(O._cross_backend_in_precision(spec, T))
    d = join((d.regime for (_, d) in O._rounding_declared_members(ops, T)), " || ")
    println(rpad(string(T), 8), rpad(label, 80), " declared: ", isempty(d) ? "none" : d)
end
