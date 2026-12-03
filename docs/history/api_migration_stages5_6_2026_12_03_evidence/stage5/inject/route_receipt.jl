# Red control (stage 5B-3, ruling 34 / D5-17): the default route records a receipt naming the route, so the
# attached and the explicit route of one beam no longer record the same receipts. Loaded by
# OCTOPUS_EXTRACT_PRELUDE before the blocks.
using Octopus
@eval Octopus function execute!(task::TrackingTask, ::Nothing; turns::Integer=1, start_turn=nothing)
    lattice = task.source_lattice
    lattice === nothing && throw(ArgumentError("execute!(task): no lattice"))
    beam = _lattice_resolve!(lattice)
    try
        beam === nothing && throw(ArgumentError("execute!(task): no attached beam"))
        _record_execution!(:beam_resolution, :cpu, (slot=1, source=:attached, lattice=_lattice_name(lattice)))
        return execute!(task, beam; turns=turns, start_turn=start_turn)
    finally
        _lattice_release!(lattice)
    end
end
println("INJECTED: a :beam_resolution receipt on the default route")
