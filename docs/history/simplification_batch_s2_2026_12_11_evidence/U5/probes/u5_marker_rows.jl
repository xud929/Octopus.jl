# Unit U5, part B (2026-12-11): what each marker row of the regime table (`_cross_backend_regime_instances`,
# src/contracts/Contracts.jl, unit U1's this session; left alone here) reads, in Float64 and Float32: the compiled
# op's type, the class the task reads (`_tracked_rounding_class`): its per-coordinate marks, bound, turns, regime,
# measured. Run on the base and on part B's tree:
#   <jl-U5> --project=<tree> <this file>
using Octopus
const O = Octopus
mark(c) = join((getfield(c, k) === :untouched ? "-" : getfield(c, k) === :bitwise ? "b" : "u") for k in (:x, :px, :y, :py, :z, :pz))
for T in (Float64, Float32), r in O._cross_backend_regime_instances(T)
    occursin("marker", r.label) || continue
    el = r.element
    op = try
        el isa Tuple ? map(compile_runtime, el) : compile_runtime(el)
    catch e
        e
    end
    c = O._tracked_rounding_class(el)
    tname = op isa Tuple ? "Tuple" : string(nameof(typeof(op)))
    println(rpad("$(T) | $(r.label)", 52), " | op ", rpad(tname, 18), " | ", mark(c), " bound ", c.ulp_bound,
            " turns ", c.turns, " measured ", c.measured, " | ", c.regime)
end
