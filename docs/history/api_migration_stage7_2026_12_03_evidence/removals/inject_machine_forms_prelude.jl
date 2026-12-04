# RED CONTROL for the stage-7 refusal testset (OCTOPUS_EXTRACT_PRELUDE; nothing in src/ changes): the four
# removed Machine-taking forms re-injected as forwarding methods, the pre-stage-7 behaviour without the
# deprecation warning (so only the refusal assertions can fail, for the defect's own reason: a task is built
# where a refusal is expected). A removable marker: this file is the only place the forms exist.
using Octopus
@eval Octopus begin
    _element_tuple(machine::Machine) = _element_tuple(_machine_only_lattice(machine, "TrackingTask (injected red control)"))
    _task_source_lattice(machine::Machine) = _machine_only_lattice(machine, "a task's line (injected red control)")
    StrongStrongTask(machine::Machine, a::Union{Symbol,AbstractString}, b::Union{Symbol,AbstractString}; kwargs...) =
        _strong_strong_task(machine[a], machine[b]; machine=machine, kwargs...)
    function StrongStrongTask(machine::Machine; kwargs...)
        names = keys(machine)
        length(names) == 2 || throw(ArgumentError("StrongStrongTask(machine): injected red control, holds $(length(names)) lattices"))
        _strong_strong_task(machine[names[1]], machine[names[2]]; machine=machine, kwargs...)
    end
end
println("INJECTED RED CONTROL: the Machine-taking forms forward again (TrackingTask(machine) through _element_tuple)")
