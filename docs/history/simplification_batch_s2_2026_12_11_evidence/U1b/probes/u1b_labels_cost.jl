# Unit U1b: the cost of building the rounding instance set whole and by label (`_rounding_instances(T; labels)`), for
# the triage's quick mode (its QUICK_SET, validation/rounding_triage.jl, five rows). Each mode in a fresh process (the
# build's first compile is most of its cost), both precisions, the time of each build printed.
# Usage: jl-U1b --project=<tree> --threads=4 u1b_labels_cost.jl whole|labels
using Octopus, Logging
const O = Octopus
const QUICK = ["class point: drift", "class point: gaussian_strong_beam", "sbend pole faces 0.1",
               "lorentz boost at 41.5 mrad (SuperKEKB)", "backlog: sbend angle 1.0e-9, L 0.5 (z through dphi / b0)"]
mode = only(ARGS)
mode in ("whole", "labels") || error("give whole or labels")
with_logger(NullLogger()) do
    for T in (Float64, Float32)
        t = @elapsed rows = mode == "whole" ? O._rounding_instances(T) : O._rounding_instances(T; labels=QUICK)
        println("$(mode) $(T): $(length(rows)) rows in $(round(t; digits=1)) s")
    end
    t = @elapsed rows = mode == "whole" ? O._rounding_instances(Float64) : O._rounding_instances(Float64; labels=QUICK)
    println("$(mode) Float64 again (compiled): $(length(rows)) rows in $(round(t; digits=1)) s")
end
