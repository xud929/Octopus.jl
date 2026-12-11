# Plan step 9d, the coordinator: which regime-table rows does the large-step warning fire on, per precision
# (fix unit FX1's note: a Float32 inside row read q 0.2500025 in the warning, inside in the class).
using Octopus, Logging, Test
const O = Octopus
for T in (Float64, Float32)
    l = Test.TestLogger()
    rows = O._cross_backend_regime_instances(T)
    with_logger(l) do
        foreach(r -> r.element isa Octopus.AbstractElementSpec && compile_runtime(r.element), rows)
    end
    w = [r for r in l.logs if r.level == Logging.Warn && occursin("design term", string(r.message))]
    println(T, ": ", length(rows), " rows, ", length(w), " large-step warnings: ",
            join(["q=$(r.kwargs[:q]) nst=$(r.kwargs[:nst]) h=$(r.kwargs[:h])" for r in w], "; "))
end
