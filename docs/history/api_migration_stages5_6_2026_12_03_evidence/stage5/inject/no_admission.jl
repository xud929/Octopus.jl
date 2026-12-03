# Red control (stage 5B-3): the process-wide storage admission and the in-flight replacement refusal
# removed, everything else of the fixed tree kept. Loaded by OCTOPUS_EXTRACT_PRELUDE before the blocks.
using Octopus
@eval Octopus _admit_storage!(reps::Tuple) = nothing
@eval Octopus function Base.setproperty!(lattice::Lattice, key::Symbol, value)
    key === :beam || throw(ArgumentError("Lattice(...): `$(key)` is fixed"))
    _lattice_check_attachment(value, "Lattice(...).beam = ...")
    return setfield!(lattice, :beam, value)
end
println("INJECTED: no storage admission, no in-flight replacement refusal")
