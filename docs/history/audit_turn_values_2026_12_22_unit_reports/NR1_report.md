# NR1 neighbour review: turn values, tasks and strong beam (uncommitted batch on 57fedefe)

Read-only review. Nothing in the repository was edited. No lead is Major.

## Read and ran

Read whole: the batch diff of the eleven files in scope; `turn_buffer.jl`, `turn_plan.jl`, `turn_record.jl`,
`reference_program.jl`; `turn_placement.jl` from line 40. Read at the call sites: `Tasks.jl` (window, both output tails,
turn loop, `_runtime_entries`, chain bind, chain validation, line append), `strongstrong/interface.jl` (output
preparation and tail, loss report, kick scales, rebind, block compile), `strong_beam.jl` (scales, constructor,
realiser), `beam_line.jl` (nested compile), `RunArtifact.jl` (outcome share, loss writer, probe bind), `rf_cavity.jl`
(accelerating map, turn reference), and `turn_values.jl`, `Knowledge.jl` where they meet the scope. Read the batch's new
tests and the public section.

Ran (`result/tva/probes/NR1/`, CPU unless said):
- `p1.jl`, `p2.jl`, `p5.jl` on the batch (`p5.jl` ends with a short CUDA check).
- `p3.jl` on the batch and on the unfixed source (`p3_batch.out`, `p3_head.out`).
- `p4_mpi.jl plain`, two MPI ranks (`p4_plain.log`). The program arm of that probe was not run.
Not run: the suite, three ranks, CUDA beyond three lines.

## Leads

### NR1-1 [Moderate, confidence high] src/tasks/Tasks.jl:2236-2241, 2341, 4409. Older than the batch; the batch fixed only the twin
Claim: with two ranks, an output-preparation refusal that only rank 0 can see leaves the other rank of a `TrackingTask`
waiting for ever.
Mechanism: a probe binds on rank 0 alone (`_ra_bind_probe!`, RunArtifact.jl:3976, returns early elsewhere), so a
duplicate probe name, or a continued group with other columns, throws on rank 0 only. `StrongStrongTask` shares that
outcome (`interface.jl:4690` and `4694`), and widening `share` now covers its tasks without a program.
`TrackingTask` has no such vote around `prepare_observers!` or `commit_run_artifact!`, with or without a program.
Its observer flush after the last turn is not agreed either (READ), where the twin uses `_agree_local` (interface.jl:4740).
Reproduction: `p4_mpi.jl plain`, `hooks=(MomentObserver(name="same"),MomentObserver(name="same"))`. MEASURED:
```
rank 0 duplicate paired: threw ... duplicate probe name "same" under /moments ...
rank 1 duplicate paired: threw ... a rank refused output preparation for a programmed collision
rank 0 duplicate single: threw ... duplicate probe name "same" under /moments ...
(rank 1 never returned from execute!; I killed it after 5 min 13 s)
```
Correct: the single task shares the outcome of its preparation, commit and flush as the paired one does. A
`docs/todo.md` row is enough if that is out of the batch.

### NR1-2 [Moderate, confidence high] src/tasks/turn_plan.jl:409-415 with src/knobs/turn_values.jl:507. New in the batch
Claim: with `turn_value_buffer` above 0 or `:auto`, a refusal can name a source and an element that have nothing to do
with it.
Mechanism: `_source_site` trusts `row.reading`. A lookahead fill that fails at a later turn leaves `reading` at that
source, and `_load_turn!` never clears it for the good turns before it. Any refusal with `current == 0` on those turns
(ring closure, momentum ratio, a turn expression, the end of the cavity chain) is then blamed on the later source.
Reproduction: `p5.jl` A2, C1 reads "regulator" (NaN at turn 3), C2 reads `sqrt(0.5-TURN)` (fails at turn 1). MEASURED:
```
k=0  turn expression for C2.hkick reading "TURN" refused turn 1: DomainError with -0.5 ...
k=4  turn source "regulator" for C1.hkick refused turn 1: DomainError with -0.5 ...
```
`p3.jl` A, closure broken at turn 1, k=4: `turn source "regulator" for C.hkick refused turn 1: ... gains do not close`.
The unfixed source listed every binding there, vague but not false. The new label test fails its source in both cases,
so it cannot see this.
Correct: keep the index beside `b.failure`, clear `row.reading` when a buffered row loads, and use the kept index only
when that stored failure is what is thrown.

### NR1-3 [Minor, confidence high] src/tasks/turn_plan.jl:432. New in the batch
Claim: a task without any `reference_program` is told that `reference_program` refused the turn.
Mechanism: `_source_site` returns the fixed text "reference_program" when no source and no tape operation failed.
`_end_turn_chain` also reaches it, for a line whose cavities carry a live `gamma0` or `e0` and no program.
Reproduction: `p3.jl` B, two `ThinRFCavitySpec`, the second with `gamma0=TurnValue(...)`. MEASURED:
```
batch  reference_program refused turn 2: ... cavity reference chain broken at thin_rf_cavity B: gamma0 = 2.771 follows 2.664
HEAD   turn source for thin_rf_cavity B (gamma0) refused turn 2: ... cavity reference chain broken: ...
```
Correct: say "the cavity reference chain", or use "reference_program" only when `plan.program !== nothing`.

### NR1-4 [Minor, confidence high] src/elements/strong_beam.jl:3147-3154. New in the batch
Claim: the new `sigz` refusal rejects a valid configuration that HEAD tracked, and its reason is false there.
Mechanism: beside a 6 x 6 covariance, `sigz` is read every turn by `_check_sigz_against_covariance`, also with explicit
slices. The comment and message say only a dispersive covariance reads it. The remedy, "Vary the slices, or drop them",
omits the one that works, dropping `sigz`.
Reproduction: `p3.jl` S, dynamic `covariance[5,5]`, explicit slices. MEASURED:
```
                     HEAD                                             batch
consistent sigz      accepted, px 6.248778624021321e-6                refused, "would go unread"
inconsistent sigz    refused turn 1, "sigz = 0.012 and ... disagree"   refused, "would go unread"
no sigz              accepted, px 6.248778624021321e-6                accepted, same px
```
Correct: refuse only when no 6 x 6 covariance is stored, or keep the refusal and name the check and "drop sigz".

### NR1-5 [Minor, confidence high] src/tasks/reference_program.jl:266-287. New in the batch
Claim: the unresolved-ramp warning depends on how the run is cut into windows, and on stations that are switched off.
Mechanism: the mean is taken over the current window, so the small first steps of a smooth ramp, which the comment calls
harmless, are judged alone when the window is short. `kicks` counts every station, but one at zero voltage scales nothing.
Reproduction: `p3.jl` R, Float32, 2.5 to 27.5 GeV cosine ramp in 20000 turns. MEASURED:
```
1 window of 20000    damping error 6.518836255020588e-6   no warning
2000 windows of 10   damping error 6.518836255020588e-6   warns "7.2e-7 ... per scaling ... about 17%"
```
`p3.jl` Z: one 2 MV station at 1 TeV is quiet; the same station beside seven at zero voltage warns "about 48%".
In Float64 no false alarm was found.
Correct: judge the program's own mean step, or the turns run so far, and count only stations with a nonzero amplitude.

### NR1-6 [Minor, confidence high] src/tasks/Tasks.jl:2334, strongstrong/interface.jl:5223, turn_record.jl:116. New in the batch
Claim: the "static knob or a spec changed" warning fires when nothing in the line changed, and when the record is complete.
Mechanism: it follows every recompile, and the recompile is triggered by the process-wide knob and spec epochs.
Reproduction: `p1.jl` F and `p5.jl` U, a program task whose line is `CorrectorSpec(hkick=amp*TURN)` or `1e-6*TURN`.
MEASURED: it warns when the hook sets a knob no element reads, when it sets `hkick` on a corrector outside the line, and
when it sets `amp`, whose effect the record holds (`hkick` column 0, 1e-6, 4.0..., my print cut the exponent; 4e-6 expected).
Correct: warn only if a static element of the new line differs, or soften the text to "may not reproduce". Paired: READ.

### NR1-7 [Minor, confidence high] src/tasks/strongstrong/interface.jl:4696. Text left behind by the wider `share`
Claim: peers of a paired task without a program are told about "a programmed collision".
Mechanism: `share` no longer depends on a program. The message does, and it does not carry rank 0's reason.
Reproduction: the "duplicate paired" line of rank 1 in NR1-1. MEASURED.
Correct: "a rank refused output preparation", with rank 0's text if it is cheap (`_ra_share_prepare_outcome` sends it).

### NR1-8 [Minor, confidence high] src/tasks/Tasks.jl:1584-1590. New in the batch
Claim: the weak-strong warning states a cause that is wrong for a Float32 overflow.
Mechanism: `Inf` also enters the new branch, and the text always blames a particle with a non-finite coordinate. The
strong-strong twin names the Float32 range.
Reproduction: `p5.jl` I, `klum=1e33`, Float32, four particles at zero. MEASURED: row `[Inf]`, all coordinates finite,
warning "A particle with a non-finite coordinate takes part in the sum ... Run under allow_lost_particles()".
The scale was chosen to overflow; ordinary beams stay far below it.
Correct: for `Inf` name the numeric range, for `NaN` keep the present text.

## Attacked and found sound

- Histories across windows (MEASURED): after 200 windows the kept maps hold the last window's three sources, `reading`,
  `pending` and `claimed` are empty. A knob moved between windows keeps the history of a delayed source.
- Retry after a failed window (MEASURED, buffer 0, 3, `:auto`): coordinates, warning count and spans equal a clean run.
- Zero-turn window (READ): commits nothing, and the outer cleanup empties `reading`.
- Shared source on four tasks in four threads (MEASURED): equal results; the maps are per task. Claims change under the
  owner lock only (READ).
- Release of ownership (READ, and the batch's test): only keys taken by the running window are given back.
- `measure` preview copy (MEASURED): moves neither the claim, the span nor the cursor of the caller's task.
- Final writer without a program (MEASURED, two ranks): single and paired, file and in memory, both ranks refuse
  together, commit nothing, and the retry succeeds on both.
- `artifact === nothing` on some ranks (READ): refused by `_agree_turn_window!` before the first turn. An error thrown
  earlier never reaches the share.
- Strong beam after a station (MEASURED): static station, repeated spec, assembly holding both, nested assemblies, beam
  built from scalars. Kicks follow 2.5, 3.5 and 4.5 GeV. Live equals static bit for bit on CPU.
- The same on CUDA (MEASURED): static, live and live-in-assembly agree with CPU to 5.6e-15.
- A precompiled station in the line (MEASURED): refused by name, so no silent entrance energy.
- Strong beam in a `StrongStrongTask` line (READ): the physics form is refused there, no beam factors are in scope.
- Strong beam under a program (READ): ring stations and the boundary profile keep their former energy.
- Closure tolerance (MEASURED): electron with the right voltage sign closes in Float32 and Float64, the wrong sign is
  refused in both. A zero voltage adds no slack (READ).
- Cost of the ramp scan (MEASURED): 0 bytes for 1e6 turns.
- Line index (READ, and the batch's test): one count per spec, hook, runtime map and marker on all three walks.
- NaN rows (READ): no reader or sum in `src` filters or accumulates luminosity rows. One validation printout takes a
  mean and will show NaN.
- Paired retune (READ): the second source check inside a window keeps the span the window started with.
- `_nominal_compile`, the chain labels, `_binding_site`, the delay type check and the two exports (READ): as commented.
