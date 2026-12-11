# Reproduction (tree 634d7d3): the remedy a BigFloat cavity's refusal names ("convert the table to BigFloat") cannot be
# followed. (1) the refusal; (2) TurnTable(::Vector{BigFloat}) throws from its digest; (3) a table built by the inner
# constructor is refused by the compile's re-digest.
using Octopus
const O = Octopus
t64 = TurnTable([0.01, -0.02, 0.03]; name="repro")
spec = ThinRFCavitySpec(197.0e6; strength=1.0e-4, gamma0=10.0, phase_noise=t64)
step(name, f) = try
    f(); println(name, ": ok")
catch err
    println(name, ": ", sprint(showerror, err)[1:min(end, 220)])
end
step("(1) compile_runtime of the spec widened to BigFloat", () -> compile_runtime(O._with_numeric_type(spec, BigFloat)))
step("(2) TurnTable(BigFloat[...]; name)", () -> TurnTable(BigFloat[0.01, -0.02, 0.03]; name="repro"))
tB = O.TurnTable{BigFloat}(BigFloat.(t64.offsets), t64.digest, t64.name, nothing)
p = Dict{Symbol,Any}(k => v for (k, v) in getfield(spec, :params)); p[:phase_noise] = tB; p[:numeric_type] = BigFloat
step("(3) compile_runtime with an inner-constructed BigFloat table", () -> compile_runtime(ElementSpec{:thin_rf_cavity}(p)))
