# U0: the regime table's rows with their edge tags and line bounds, and today's class of every census instance
# (tree 65d772b; for the row rule and the declared list's start). Output: rows_dump.tsv beside the census outputs.
ENV["OCTOPUS_TRIAGE_ONLY"] = "__u0_no_instance__"
const WT = "/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a08c932848163dc91"
redirect_stdout(devnull) do
    include(joinpath(WT, "validation", "rounding_triage.jl"))
end
using Logging
quiet(f) = with_logger(f, NullLogger())
out = "/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U0/rows_dump.tsv"
open(out, "w") do io
    println(io, "# jl-U0 u0_rows_dump.jl (tree 65d772b)")
    println(io, join(["source", "label", "T", "edge", "side", "line_bound", "class_turns", "class_measured", "bound", "regime"], '\t'))
    for T in (Float64, Float32)
        for r in quiet(() -> O._cross_backend_regime_instances(T))
            cls = quiet(() -> O._tracked_rounding_class(r.element))
            e = r.edge
            println(io, join(Any["regime", r.label, T, e === nothing ? "-" : string(e[1]), e === nothing ? "-" : string(e[2]),
                                 r.line_bound === nothing ? "-" : string(r.line_bound), cls.turns, cls.measured,
                                 something(O._cross_backend_bound(cls, T), "-"), replace(cls.regime, '\t' => ' ')], '\t'))
        end
        for inst in all_instances()
            inst.group == "regime" && continue
            el = quiet(() -> inst.build(T))
            cls = quiet(() -> O._tracked_rounding_class(el))
            println(io, join(Any[inst.group, inst.label, T, "-", "-", "-", cls.turns, cls.measured,
                                 something(O._cross_backend_bound(cls, T), "-"), replace(cls.regime, '\t' => ' ')], '\t'))
        end
    end
end
println("rows dump DONE")
