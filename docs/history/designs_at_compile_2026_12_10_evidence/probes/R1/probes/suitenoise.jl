# R1 probe: which suite-reachable element sets make the large-step warning fire: the regime rows
# (`_cross_backend_regime_instances(T)`) and every registry example, both precisions.
using Octopus, Test, Logging
const O = Octopus
for T in (Float64, Float32)
    rows = O._cross_backend_regime_instances(T)
    logs = Test.collect_test_logs() do
        for r in rows
            try
                el = r.element
                el isa O.AbstractElementSpec ? compile_runtime(el) : nothing
            catch
            end
        end
    end[1]
    w = filter(l -> l.level == Logging.Warn && occursin("design term", string(l.message)), logs)
    println("regime rows ", T, ": ", length(rows), " rows, large-step warnings ", length(w), " ", [(l.kwargs[:q], l.kwargs[:nst_needed]) for l in w])
end
logs = Test.collect_test_logs() do
    for s in registered_element_specs(); try compile_runtime(s) catch end; end
end[1]
println("registry examples: large-step warnings ", count(l -> l.level == Logging.Warn && occursin("design term", string(l.message)), logs))
