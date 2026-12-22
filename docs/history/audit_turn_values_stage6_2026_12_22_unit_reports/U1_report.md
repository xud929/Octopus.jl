# U1 — TrackingTask admission and exit

Independent source pass on 5ba0316f plus the stage 6 changes, Tasks.jl
blob a7a698a7. Read every line of src/tasks/Tasks.jl at 1240–1420,
1580–1850, 2010–2055 and 2110–2388 and src/tasks/reference_program.jl
at 1–399. Compared src/tasks/RunArtifact.jl at 2350–2476, 3555–3615,
3657–3704 and 4704–4751 with the compile and exit paths. Read the scope,
AGENTS.md, docs/HANDOFF.md, docs/comprehensive_audit.md and the October 18
full audit's summary and queue. Source probes only.

### LEAD U1-1 [Major, confidence med] src/tasks/Tasks.jl:1691
Claim: An oversized but representable turn count on one rank may strand another rank before the window comparison.
Mechanism: The size hint for the timing vector follows compile agreement and precedes shard resolution and window agreement.
Repro: `awk '/^function _execute_tracking_window!/{w=1} w&&/sizehint!\(task.turn_times/{s++} w&&/_mp_resolve_shard/{print s+0;exit}' src/tasks/Tasks.jl` returned 1. Check the window conversion for typemax(Int) first. Use record_turn_times=true and turns = rank == 1 ? typemax(Int) : 1 in a bounded launch. Require two refusals and no motion.

### LEAD U1-2 [Major, confidence med] src/tasks/Tasks.jl:2287
Claim: A local stale compile refusal could bypass the peer's row agreement.
Mechanism: The process-local epochs in reference_program.jl at 175–180 can lead into the program identity check, compilation and continuation at Tasks.jl lines 2290–2303. A peer may proceed to refresh at 2314.
Repro: `awk '/^function _execute_tracking_task!/{l=1} l&&/_runtime_entries_stale\(task\)/{r=1} r&&/_agree_line_compile|_mp_global_count/{c++} r&&/_continue_turn_window!/{print c+0;exit}' src/tasks/Tasks.jl` returned 0. Have an observer replace the program after turn zero on one rank. Require two refusals, one tracked turn and no commit. Check whether observer mutation is supported.

### LEAD U1-3 [Moderate, confidence high] src/tasks/Tasks.jl:1840
Claim: A root-only output failure after the last gather can leave non-root task positions advanced.
Mechanism: RunArtifact.jl lines 3561–3563, 3665–3667 and 4713–4716 return early without a file. Tasks.jl lines 1839–1848 have no shared outcome before stream and turn commit. Compare the prepare protocol at RunArtifact.jl lines 2416–2435.
Repro: `awk '/^function _execute_tracking_window!/{l=1} l&&/_record_beam_reference_outcome!/{r=1} r&&/_agree_line_compile|_mp_global_count|_ra_share_prepare_outcome/{c++} r&&/_commit_turn_streams!/{print c+0;exit}' src/tasks/Tasks.jl` returned 0. Inject a root-only throw before the finalizer and check for one refusal and one advanced rank.

Window conversion, entrance and design checks, nominal compilation and
hook refusal sit inside the same agreement at Tasks.jl lines 1621–1667
and reference_program.jl lines 261–288. Both outcomes contribute one
count. Programs bypass the fast path. The first row precedes prepare and
is reused at loop entry (Tasks.jl lines 2049–2053, 2174–2189, 2281 and
2314). External steps use the momentum ratio. Local station closure
avoids an extra step (Tasks.jl lines 2321–2325, reference_program.jl
lines 116–123, 233–236 and 372–390). The ordinary success path commits
after output, then transitions the beam at lines 1847–1849 and 1285–1289.

The coordinator handles reproductions and cross-file checks. This unit ran
no Julia, MPI, CUDA, tests, numerical derivations or runtime contracts.
General I/O recovery is outside scope.
