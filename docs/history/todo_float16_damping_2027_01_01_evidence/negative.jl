# Negative control for an isolated Julia process only. Restore just the
# earlier validator in memory. The working checkout stays unchanged.
using Octopus
let path = "src/elements/radiation.jl"
    old = read(`git show 308afd665155969f8e0570a062f70a6390213d95:$path`, String)
    start = findfirst("function _validate_lumped_rad_parameters(", old)
    expr = first(Meta.parse(old, first(start)))
    @assert expr.head == :function && occursin("return enabled", string(expr))
    Core.eval(Octopus, expr)
end
