# NR: neighbour review of the Float32 solver on Float64 beams

Tree: main at f478730e plus the uncommitted change, read and run 2026-12-24 01:05 to 01:40. The tree was being edited meanwhile; each lead says what I saw. Nothing in the repository was changed. Probes and logs: `result/f32/probes/nr_*`.

**Verdict.** No defect found in the copy mechanism under the default options. One accuracy hole under two non-default soft-Gaussian drifts (L1). One suite block is still red, three more were red and have been edited since (L2). The rest is minor.

## Read and ran

Read: `collision_copy.jl` in full, the whole diff, the design note and record, every `collide!` method, the task's preflight, collide, retune and pairing code, `gaussian.jl`, the CPU and CUDA slicers, the shard scope, the workspace and Green-cache keys, the snapshot codec, `ExecutionMeasurement.jl`, and all pz uses of the grid solvers.

Ran:
- CPU, 54 solver/option variants, degenerate beams, lost and out-of-range input, stated scales (`nr_cpu`).
- GPU, 53 variants against the CPU and against Float64, slicings, lost and NaN input, memory, resize, error and retry (`nr_gpu`, `nr_gpu2`).
- Stations, task reuse, artifact after an error, `measure_execution`, report, snapshot and overlay (`nr_task`, `nr_task2`, `nr_task3`).
- MPI at 3 ranks, `shard=:balanced`, with empty shards, a NaN on one rank and a rank whose particles are all lost (`nr_mpi`), and a Float64 control (`nr_mpi64`).
- The pz error by drift (`nr_drift`). The growth script's gate arm (`nr_gate_arm`, PASS with wide margins).
- 42 suite blocks that pair Float32 with a solver (`nr_suite_blocks.log`) and 7 structural sweeps of core.jl (`nr_core_blocks.log`, all green). Not run: the full gate, the fast lane, whole suite files.

## Leads

### L1. Moderate, certain. `virtual_drift = :exact` and `:chromatic` still have the 22% pz error the design calls a fault
- Where: `collision_copy.jl:36-38, 66, 69`; design note lines 65-69; `public_api.md` (the accuracy paragraph).
- Mechanism: these drifts read pz, so the copy holds the whole energy deviation. The proton's change, near 1e-9, is accumulated on a Float32 number near 7e-4. That is the failure the record removed for Hirata ("wrong by 23% of its kick").
- MEASURED (`nr_drift.log`; EIC beams, 15 slices, 200,000 per beam, rms error of the pz change over its rms, against the Float64 solver):

| Drift | electron | proton |
|---|---|---|
| hirata | 9.6e-7 | 1.3e-4 |
| chromatic | 4.5e-3 | 0.222 |
| exact | 4.5e-3 | 0.222 |

- The proton error also has a mean of 4.3% of the rms change (statistical error 0.05%), so it is not purely random. px is unaffected (1.7e-6).
- Weight: the absolute error is 1.9e-10 per collision, about 3e-7 of the energy spread, so I expect little effect on the beam. But it is some 40 times the sampling noise the design compares against (5e-3), and nothing says so. The suite checks only x for these drifts (the `gap` test).
- Expected: state the number in the design's Limits, the solver docstring and `public_api.md`, or refuse or warn for a Float32 solver with these drifts on Float64 beams. A repair would carry pz as a base plus a change inside the kernels.

### L2. Major for the gate, certain. Suite blocks that pin the old rule
- STILL RED at 01:39: `test/suite/strong_strong.jl:10069-10071`, in "A mixed Float32/Float64 beam pair is refused by name ...". It expects `PICPoissonSolver{Float32}` on Float64 beams to be refused with "and the beams are Float64:". The pair is now accepted and fails later for another reason. MEASURED: 51 pass, 1 fail (`nr_mixed_pair.log`, on the current file).
- Red in my runs, edited since by someone else, not rerun by me: `strong_strong.jl:3331` (docstring text; 15 pass, 1 fail), the loop near `strong_strong.jl:8451` (28 pass, 2 fail), `lattice_machine.jl:3210` (116 pass, 1 fail).
- Expected: use the pair that is still refused, `PICPoissonSolver{Float64}` on Float32 beams. The other 38 of the 42 blocks passed.

### L3. Minor, certain. A coordinate of Inf becomes NaN, and a finite one beyond 3.4e38 is destroyed
- Where: `_changed`, `_changed_pz`, `_copied_pz` (`collision_copy.jl:66-69`). Inf - Inf is NaN, and the design says such a particle "stays as it was".
- MEASURED (`nr_cpu.log` C and D, all four solvers, lost particles allowed): x = Inf, y = -Inf, pz = Inf come back as NaN; a Float64 solver leaves them. x = 1e39 becomes NaN without a word; a Float64 solver leaves 1e39.
- Weight: apertures mark losses with NaN, so real losses are unaffected. The new test checks only the finite coordinates.
- Expected: add the change only where it is finite, or correct the sentence.

### L4. Minor, certain. When the copy overflows and the beam is finite, the refusal blames particles that are fine
- Where: the `catch` in `_collide_on_copies` (`collision_copy.jl:142-147`). `_check_collision_input` finds the beams finite, so the copy's own message is rethrown.
- MEASURED: `GaussianPoissonSolver{Float32}(; kbb1=1e40)` on finite beams says "134 of 400 macroparticles have a non-finite coordinate; first at index 1 with x=-Inf" and tells the reader to inspect upstream tracking (`nr_task2.log` G). On CUDA, x = 1e39 at particle 1777 is reported as "first at index 453" for PIC (an index within the slice) and "1496 of 2000 ... first at index 1" for the soft Gaussian (`nr_gpu2.log` C).
- Related: the typed constructor silently stores `kbb1=1e40` as Inf and `1e-50` as 0; an untyped solver on Float32 beams refuses such values by name (`_check_solver_value_in_type`). This predates the change, but typed Float32 solvers now meet Float64 users.
- Expected: when both beams are finite, say that the value left the Float32 range inside the collision.

### L5. Minor, certain. Texts and records that are now inexact
- The `:strong_strong_collision` receipt's derived `kbb1`, `kbb2` on a static line are computed from the Float64 beams (`interface.jl`, `_strong_strong_collide!`), while the collision derives them again in Float32 from the copies. They agree to about 1e-7. The docstring of `_solver_kick_scales` says "the kick scales the collide uses". READ.
- `configuration_report` answers `field_workspace_type = Float32` with the reason "the PIC field mesh ... is in the beams' type on both backends" for Float64 beams (`interface.jl:2326`, also 1008). MEASURED (`nr_task.log` D).
- `_warn_nonfinite_luminosity`'s docstring still names Float64 beams as the only remedy. READ.
- The record (`float32_solver_on_float64_beams_2026_12_24.md`) names one possible growth effect, the PIC electron at two standard errors. Its own evidence has the PIC proton y at four: 4.4e-9 +- 1.1e-9, 0.35% of the growth (`growth_pic.txt`). `VALIDATION_PLACEHOLDER` is still in the file, `GROWTHWALL` in `validation/README.md` is gone since.

### L6. Minor, READ only (one GPU here). The cached copies are not keyed by device
- Where: `_collision_copies!`, `fits` (`collision_copy.jl:58-62`) compares length and array type. `_cuda_pic_workspace!` keys by device id.
- Mechanism: a task whose policy names no device takes it from the beams. Reused with beams of the same size on another GPU, it would get copies that live on the first one.
- Expected: put the device id in the key, as the workspaces do.

### Found on the way, not caused by this change
- Moderate, certain: `interaction_grid=:source_slice` under MPI refuses finite beams when a rank holds no live particle of the field beam. `pic_cpu.jl:892` treats that rank's untouched extrema (Inf) as non-finite data. MEASURED at 3 ranks with 2 + 3 particles, and with one rank's particles all lost: "source-slice union bounds (on another rank)", with the Float32 and the Float64 solver alike (`nr_mpi_3.log`, `nr_mpi64_3.log`); the undivided run is fine.
- Minor, certain: `green_type=:lattice` refuses in Float32 on my 32 x 32 case, "(2.9999998, -3.999998) cells" apart, on Float32 beams as well as on copies; Float64 runs (`nr_task2.log` F). The option is experimental, but the design says every solver takes part.

## Attacked and found sound

- pz is never read by PIC, GPIC, spectral or Hirata soft-Gaussian: x, px, y, py, z bit-identical with pz zeroed on every CPU variant that runs (slice_pair, source_slice, node, linear, quadratic, TSC, longitudinal_kick on and off, sequential, coupling_tol=0, grid_free, include_sigma_xy). CUDA kernels by reading.
- GPU against CPU particle by particle: at most 2.4e-5 (px), 7.9e-5 (py), 5.7e-4 (pz, 7.9e-4 with `:exact`) of the largest change at 4 slices, on every route including non-indexed, non-batched, sequential and node. Unsupported combinations refuse as before.
- `_PREPARED_SLICES`: equal slicings on two beams, different overrides, `:equal_count` ties on quantized z, 30 slices with empty ones, `:specified`, one slice. All match the CPU. No solver slices again after a kick, and a lookup that misses only slices again.
- One particle, 2 against 3, 1 against 400: the same answer or refusal as native Float32 beams. All lost: refused by name on both backends.
- Lost particles allowed, NaN in x, z or pz, Inf in px: finite coordinates of the dead untouched, the living agree between backends.
- NaN with losses off: refused with the beam's own index, beams unmoved, on both backends; a NaN in pz alone passes, as with a Float64 solver.
- Error in a task: beams unmoved, turn cursor kept, the retry equals a bare collide, the artifact continues with the right turns.
- MPI at 3 ranks: 1e-5 to 6e-5 of the motion, empty shards included; a NaN on one rank makes every rank refuse, no hang.
- Two collisions with different solvers, beams of changing size and type on one task: equal to a fresh task. PIC with `green_cache` differs from a fresh task by the same 4.6% with a Float64 solver, so it is the cross-turn cache and not the copies.
- Stations with a local energy and stated scales: all four solvers, same E0, kicks at the Float32 level. A stated Float32 scale survives the Float64 round trip.
- `measure_execution`: beams and the task's cache untouched, one and four threads bitwise equal.
- Snapshot, read-back, overlay, second snapshot: the marker is kept and the runs are equal, four solvers.
- Memory: a task holds 36 bytes per particle, constant from turn 1 to 31. A bare `collide!` leaves about 122 bytes per particle as garbage each call and nothing after a collection. No leak.
- No cache or workspace is keyed by the identity of a representation; the shard scope is, and the copies are entered in it.
- Core.Box, docstring, export, snapshot-name and architecture sweeps: green.
