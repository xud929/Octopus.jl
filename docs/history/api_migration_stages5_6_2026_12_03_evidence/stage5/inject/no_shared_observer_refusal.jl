# Red control (stage 5B-4, ruling 33): the shared-observer refusal removed, so one BPM in both lines records both
# beams again; run after the testset's shadowing fix, so its readings pin is exercised. OCTOPUS_EXTRACT_PRELUDE.
using Octopus
@eval Octopus _refuse_shared_line_observers(blocks1, blocks2) = nothing
println("INJECTED: no shared-observer refusal")
