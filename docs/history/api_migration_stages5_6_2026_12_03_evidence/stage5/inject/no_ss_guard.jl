# Red control (stage 5B-3): the strong-strong per-task guard removed (the pair refusals and the storage
# admission kept). Loaded by OCTOPUS_EXTRACT_PRELUDE before the blocks.
using Octopus
@eval Octopus function _execute_strong_strong!(task::StrongStrongTask, beam1::Beam, beam2::Beam, sources;
                                              turns::Integer=1, start_turn=nothing)
    beam1 === beam2 && throw(ArgumentError("are the same Beam"))
    admission = nothing
    try
        admission = _admit_storage!((beam1.rep, beam2.rep))
        return _execute_strong_strong_window!(task, beam1, beam2; turns=turns, start_turn=start_turn)
    finally
        _release_storage!(admission)
    end
end
println("INJECTED: no strong-strong per-task guard")
