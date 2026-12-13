# s_solenoid_rv3.jl (unit S, 2026-12-13; the third review pass's leads RV3-13 and RV3-14): the rounding reader's verdict
# (`_rounding_read`, CPU arm, every turn to 3, the suite's 400 particles and the census's 2000) on this tree for the
# magnets the leads name and the band's new rows: RV3-13's solenoid with a quadrupole at nst 1 and 3.14 rad per body step,
# the plain solenoid just past the old upper edge (3.25, 3.26), just below the old lower edge (3.03), the band's largest
# reading (L 0.1 at pi) and its multipole twin. Per instance: the declaration it reaches, green or RED and the first
# violation. Usage: julia --project=. s_solenoid_rv3.jl
using Octopus, Logging
const O = Octopus
rows = (("RV3-13: L 0.8, a quadrupole of 0.2, nst 1, 3.14 rad per body step", SolenoidSpec(L=0.8, ks=15.7, kn=(0.0, 0.2), nst=1)),
        ("RV3-14: plain L 0.8, 3.25 rad per step", SolenoidSpec(L=0.8, ks=2 * 3.25 / 0.8)),
        ("RV3-14: plain L 0.8, 3.26 rad per step", SolenoidSpec(L=0.8, ks=2 * 3.26 / 0.8)),
        ("plain L 0.3, 3.03 rad per step (under the old lower edge)", SolenoidSpec(L=0.3, ks=2 * 3.03 / 0.3)),
        ("plain L 0.1 at pi per step", SolenoidSpec(L=0.1, ks=2 * 3.1416 / 0.1)),
        ("a quadrupole at nst 1, L 0.1, at pi per body step", SolenoidSpec(L=0.1, ks=2 * 3.1416 / 0.05, kn=(0.0, 0.2), nst=1)))
for T in (Float64, Float32), n in (400, 2000), (label, spec) in rows
    el = O._cross_backend_in_precision(spec, T)
    r = with_logger(NullLogger()) do
        O._rounding_read(label, el, T; turns=3, arms=:cpu, n=n)
    end
    d = r.declared === nothing ? "none" : r.declared.regime
    println(rpad(string(T), 8), rpad(string(n), 5), rpad(label, 68), isempty(r.violations) ? "green" : "RED ($(length(r.violations)))",
            " declared: ", d, isempty(r.violations) ? "" : "; first: " * first(first(r.violations), 220))
end
