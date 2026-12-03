# Red control (stage 5B-3, plan 2.13): the default route does work per turn (here: one execute! per turn plus a
# 4 kB allocation per turn), which the allocation-slope pin must catch. Loaded by OCTOPUS_EXTRACT_PRELUDE.
using Octopus
const _INJECT_SINK = Ref{Any}(nothing)
@eval Octopus function execute!(task::TrackingTask, ::Nothing; turns::Integer=1, start_turn=nothing)
    lattice = task.source_lattice
    lattice === nothing && throw(ArgumentError("execute!(task): no lattice"))
    beam = _lattice_resolve!(lattice)
    try
        beam === nothing && throw(ArgumentError("execute!(task): no attached beam"))
        for k in 1:turns
            Main._INJECT_SINK[] = Vector{Float64}(undef, 512)
            execute!(task, beam; turns=1, start_turn=k == 1 ? start_turn : nothing)
        end
        return beam
    finally
        _lattice_release!(lattice)
    end
end
println("INJECTED: per-turn work on the default route")
