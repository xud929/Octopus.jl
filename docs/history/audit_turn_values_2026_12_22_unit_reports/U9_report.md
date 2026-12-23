# Unit U9 report: strong-strong plans and couplings, MPI agreement (turn values audit, 2026-12-22)

Tree: commit 57fedefe (`.claude/worktrees/tva-base`), read-only. Julia 1.12.4 through the unit's own depot. CPU at 1, 2 or
4 threads, CUDA under a 2 GiB limit, MPICH at 2 and 3 ranks with two threads per rank. Probes and logs:
`result/tva/probes/U9/`.

## Region and provenance

Read whole: `docs/design/turn_values.md` sections 0, 3, 4, 8, 9, 11; `docs/theory/programmed_ring.md`;
`docs/design/multi_process_policy.md` introduction, "Reference programs in a tracking task", "Paired reference programs",
steps 4a to 4b, the consistency statement and "Determinism"; `docs/public_api.md` from "Turn values and reference
programs" through "Generators and buffering"; `src/tasks/turn_buffer.jl`, `turn_plan.jl`, `turn_segments.jl`,
`turn_record.jl`, `reference_program.jl`; in `strongstrong/interface.jl` the task struct, constructor, admission, window,
preflight, kick scales, paired refresh, rebind, turn loop, block compile and station walk (lines 3527 to 4275 and 4355 to
5880 except the luminosity-schedule and CUDA-logging helpers); in `Tasks.jl` the agreement helpers, the window, the two
loops, the chain bind; `test/mpi_program_check.jl`; the paired testsets of `reference_preparation.jl` and
`strong_strong.jl`.
Read at the points where a scale enters: `slicing.jl` 100 to 225, `gaussian.jl` 1 to 125, `gaussian_pic.jl` 270 to 300,
`pic_cpu.jl` 660 to 735 and 1030 to 1060, `spectral.jl` 325 to 350 and 1775 to 1935, `pic_cuda.jl` (three entries); the
other CUDA entries by grep. `ext/OctopusMPIExt.jl` lines 60 to 288.
Everything marked MEASURED below was executed.

## Leads

### LEAD U9-1 [Moderate, confidence high] src/tasks/Tasks.jl:1837 and src/tasks/strongstrong/interface.jl:4574
Claim: MEASURED. Under MPI, when rank zero's end-of-window artifact write fails and the task has no reference program, the
other ranks return normally and commit the turn cursor and the generator state, while rank zero commits nothing.
Mechanism: the outcome of the final writer is shared only under `share = art !== nothing && reference_program !== nothing
&& _mp_nranks() > 1` (the paired task: `!all(isnothing, task.reference_programs)`). The condition should follow what is
committed after it, `_commit_turn_streams!` and `next_turn`, which happens for every task. Stage 6 rated the same
defect Major for program tasks (its U1-3) and repaired that arm only; a task whose dynamic inputs are generators is the
unrepaired neighbour. `docs/public_api.md:1197` ("If a window fails, the task cursor and generator state stay at the
window entrance", the paragraph on multiple MPI ranks) and the StrongStrongTask docstring ("commits both references and
its generator positions together after successful output") promise the opposite. Consequence: the next window on the same
tasks is refused at every attempt (cursor 0 against 1), so there is no silent wrong physics, but a caller on a peer rank
is told that a failed window succeeded, and the documented retry is impossible.
Repro: `mpi_launch.jl 2 150 mpi_tail.log mpi_tail.jl` (an observer deletes `/beam_references/current_value` in its
finalizer, as `test/mpi_program_check.jl` does). With an OrnsteinUhlenbeck kick and no program, TrackingTask and
StrongStrongTask both give rank 0 `threw`, next_turn 0, committed 0 and rank 1 `returned`, next_turn 1, committed 1;
correct is 0 and 0 on both, as measured with a program. The second window then throws "turn values disagree across ranks".

### LEAD U9-2 [Minor, confidence high] src/tasks/turn_plan.jl:329, called from src/tasks/strongstrong/interface.jl:5129
Claim: MEASURED. A disagreement of the marker energies or kick scales is refused with the text "reference_program boundary
or station maps differ", also when the task has no reference program and the difference is a solver's explicit `kbb1`.
Mechanism: `_refresh_collision_turn!` passes the digest of the collision scales through the `signature` slot of
`_turn_vote`, whose only message is the one of the program vote. The refusal is right, the named cause is wrong.
Repro: `mpi_launch.jl 2 120 x.log mpi_hang.jl override` (single-pass lines, no program, `kbb1` 2e-9 on rank 0 and 1e-9 on
rank 1): both ranks throw "... refused turn 0. reference_program boundary or station maps differ". Expected: a message
naming the collision energies or kick scales.

### LEAD U9-3 [Minor, confidence high] src/tasks/turn_plan.jl:402
Claim: MEASURED. A per-turn refusal in a StrongStrongTask does not say which beam's line it came from.
Mechanism: `_refresh_plan!` builds the text from the binding labels alone. `_check_strong_strong_turn_window` adds "in
beam i's line", stating as its reason that both lines can have identical placement names; the per-turn route has the same
need and no such wrapper. A source failure also lists every binding of that plan instead of the reader of the source (D6:
"a refusal names the field, the element, the turn value and the turn").
Repro: `p4_misc.jl`, line "f same lattice twice": one lattice in both slots, a kick infinite at turn 1, gives "turn source
for corrector c1 (hkick) refused turn 1: ... turn source q has non-finite value Inf", with no beam. A ring in line 2 that
does not close gives "turn source for thin_accelerating_cavity  (reference_program) refused turn 0", also without the beam.

### LEAD U9-4 [Minor, confidence high] docs/public_api.md:941 and :970
Claim: MEASURED. The second example of the section fails in the session that ran the first.
Mechanism: example 1 declares `@knob ring.E0`, which binds the constant `ring` in Main; example 2 assigns
`ring = (station, ...)`.
Repro: `docs.jl` runs the fenced blocks in order: block 2 throws "invalid assignment to constant Main.ring". In a fresh
session block 2 and the MPI block that builds on it both run (`docs_mpi.jl`, 2 ranks). All other non-MPI blocks through
"Turn Modulation" ran. Renaming the tuple or the knob root cures it.

### LEAD U9-5 [Minor, confidence high] docs/design/multi_process_policy.md:37 and :49
Claim: READ. The policy note states the constructor as `MultiProcessExecutionPolicy(; threads, ranks, shard)` composing
`CPUThreadsExecutionPolicy(threads)`, and prints `ResolvedCPUExecutionPolicy` with two fields.
Mechanism: the option `turn_value_buffer` (`src/policies/Policies.jl:358`) and the third field (line 638) were not added
to this section, although the later section "Reference programs in a tracking task" votes on the buffer.
Repro: `grep -c turn_value_buffer docs/design/multi_process_policy.md` gives 0.

## Observations that are not leads

- With identical seeds, sources and programs, a static setting that differs between ranks and enters no turn expression
  can pass: a single-pass station with phase -0.3 on one rank and +0.3 on the other, equal gain, no program, ran on
  both. The note requires identical definitions and limits the map check to programmed turns.
- An observer that throws on one rank and is caught by the caller leaves the peer waiting (killed at 75 s). The note
  excludes callback failures. A typed solver meeting Float32 beams on one rank only is refused before the communicator is
  activated and also leaves the peer waiting; the suite pins that order on purpose.
- A physics-form Gaussian strong beam inside a strong-strong line is refused ("no beam is in scope"), with or without a
  program. An explicit `kbb` with a turn value works there and is restored after an error.

## Clean

1. Couplings against an independent chain (`p1_chain.jl`), MEASURED. A 900-particle proton beam (1e11) in a ring with two
   stations and two markers sharing one solver object, against a 700-particle electron beam (4e10) with an external
   program or none, three turns, energy steps to 12 percent. The oracle applies my own transcription of the station map
   and velocity slip, my own rescaling between turns, and a one-turn static StrongStrongTask at each local energy.
   Largest relative coordinate difference: 2.8e-13 over ten CPU routes (soft Gaussian with and without sigma_xy; PIC
   slice_pair wavefront and sequential, source_slice, node; Gaussian-PIC; spectral longitudinal, transverse, grid_free)
   and 4.1e-13 over five CUDA routes. Each in both beam orders, with one beam unprogrammed, with `kbb1 = 0` and with
   `kbb1 = -3e-8`, at K = 0 and 2. Receipt scales equal the static task's and q_a q_b r0_a N_b m_a / E_a exactly.
   Control: using the entrance energy instead of the local one gives 3.8e-1. The package's r0 mc2 agrees with
   e^2/(4 pi eps0) in CODATA 2018 to 6.7e-10.
2. Station bookkeeping (`p4_misc.jl`), MEASURED: stations repeated, off crest, inside a tilted girder and displaced, four
   markers, single pass and programmed, static and dynamic voltage: marker energies right to 2.2e-16, kbb E0 constant to
   2.2e-16. Energy keys gamma0, p0c and brho give the same marker energies.
3. Units, MEASURED: an observer at the end of a line without stations sees the coordinates before the external step; at
   the end of a ring it sees the final ones. The boost maps read no reference energy (READ).
4. Sharing (`p3_share.jl`), MEASURED: white, pink, spectral, OU, random walk, iterator, function, table and correlated
   sources in both lines, delays (0,0), (2,0), (0,2), (3,1), K = 0, 1, 7, windows of 5, 0 and 4 turns, with and without a
   program: 216 cases, equal numbers in both beams, the recorded columns equal the kicks applied, the iterator called once
   per turn in order. Equal draws from two declarations warn; a generator in a second task is refused; one lattice in both
   slots shares its generator. Control: expecting a delay longer by one turn turns every OU case red (`p3_control.jl`).
5. Retune by an in-line action with a program on one beam and a generator shared with the other, MEASURED: 16 of 16 cases
   (K = 0, 1, 3, 7; either beam; action in either line) reproduce the record and the kicks.
6. Errors (`p2_state.jl`), MEASURED: a failing source in either beam, at the first or fourth turn, K = 0, 1, 7, with an
   artifact: cells, buffers, generator handles and the strong beam's nominal kbb are restored, and a retry from the
   entrance coordinates equals a fresh task bit for bit. Two tasks sharing one PIC solver, interleaved, equal the separate
   runs. A replaced second beam gets the right coupling; a beam at the wrong energy is refused.
7. MPI, MEASURED at 2 and 3 ranks (`mpi_child.jl`): a divided TrackingTask with noise, pink noise, OU, delays, iterator,
   function, moving quadrupole, harmonic RF and program, with and without stations, K = 0, 3, :auto, 257 particles and one
   particle (ranks with none), windows of 4, 0 and 3 turns: bitwise equal to one process (24 and 36 comparisons). Paired
   programs with five solver routes: scales bitwise, coordinates within 1.9e-15.
   At 2 ranks, 120 of 120 one-rank faults (a function that throws, is infinite or differs; an iterator that throws or ends
   early; either beam; turn 0 or 4; K = 0, 3, 7) are refused on both ranks at the exact turn with the exact prefix, and
   none hangs. Different K, seed, RNG method, window length, later program entry, knob constant, station phase under a
   program, and a zero of opposite sign are refused on all ranks; a retry equals a fresh run bit for bit.
8. Digests (READ and MEASURED): SHA-256 over all populated registers, constants and unused outputs included. A NaN is
   refused at the source before it can reach a comparison. The scale digest covers energies and both scales.
9. The paired and MPI tests assert what their titles say (READ): exact scales and replayed coordinates for every solver
   family and route, vote counts, prefixes, writer ownership and commit state.

## Unchecked

- CUDA routes other than gauss, PIC slice_pair and node, Gaussian-PIC and spectral at their defaults (the suite's paired
  test covers more routes; not run here). Float32 beams in my chain (read in the suite's test only).
- More than three ranks; `shard = :balanced` at two ranks; faults at three ranks beyond the admission set.
- `measure_execution` with paired programs, the TOML codec, and luminosity values (no energy enters their scale: READ).
- The non-turn-value parts of `mpi_seam_check.jl` and `test/suite/mpi.jl`. No suite testset was executed by this unit.
- Allocation of the paired refresh was measured only as a difference: 448 B more per turn with programs on two short lines
  without a marker (`p5_alloc.jl`); not attributed.
