# Red control (stage 5B-3): the strong-strong pair refusals removed (one Beam in both slots, shared
# coordinate storage), the guard and the admission kept. Loaded by OCTOPUS_EXTRACT_PRELUDE.
using Octopus
@eval Octopus function _execute_strong_strong!(task::StrongStrongTask, beam1::Beam, beam2::Beam, sources;
                                              turns::Integer=1, start_turn=nothing)
    _begin_tracking_task_mutation!(task,
        "a StrongStrongTask cannot execute concurrently or recursively; use independent tasks for parallel runs")
    admission = nothing
    try
        admission = _admit_storage!((beam1.rep, beam2.rep))
        return _execute_strong_strong_window!(task, beam1, beam2; turns=turns, start_turn=start_turn)
    finally
        _release_storage!(admission)
        _end_tracking_task_mutation!(task)
    end
end
println("INJECTED: no strong-strong pair refusals")
