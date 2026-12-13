# rv3_wide_one.jl (reviewer RV3, 2026-12-13): one wide strong beam (1 mm, kbb 1e-4) at each eta given, read by the
# rounding reader (N 2000, 3 turns, CPU arm, witness=true), its violations printed in full (which coordinates read B).
# Usage: julia --project=. --threads=4 rv3_wide_one.jl <eta> [<eta> ...]
using Octopus, Logging, Printf
const O = Octopus
println("# tree ", (try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end))
for a in ARGS
    eta = parse(Float64, a)
    spec = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0),
                                                                          sigma=(1.0e-3 * sqrt((1 + eta) / (1 - eta)), 1.0e-3)))
    el = O._cross_backend_in_precision(spec, Float64)
    r = with_logger(NullLogger()) do
        O._rounding_read("wide eta $(eta)", el, Float64; turns=3, arms=:cpu, n=2000, witness=true)
    end
    println("eta ", eta, ": declared ", r.declared === nothing ? "none" : r.declared.regime, ", ", length(r.violations), " violations")
    foreach(v -> println("    RED ", first(v, 260)), r.violations)
end
