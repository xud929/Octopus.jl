# One meaning of a lost macroparticle: the strong-strong task follows the weak-strong convention (2026-11-28)

The derived-scale campaign of the night before
(`strong_beam_derived_scales_2026_11_28.md`) had to say what the weak-strong
element's luminosity scale divides by and found the framework holding two
answers. The weak-strong element, every weak-strong script before it, and the
strong-strong PIC solvers divide by the beam's WHOLE macroparticle count:
each macroparticle stands for `npart / n_total` real particles for the run,
and a dead one takes that share of the bunch with it, so the force it exerted
and the luminosity it contributed fall with the survival fraction. The
strong-strong soft-Gaussian and spectral solvers divided by the LIVE count:
their slice weights were live fractions summing to one, so a dead
macroparticle redistributed its share over the survivors and neither the kick
nor the luminosity fell. The second rule was the 2026-10-18 audit's F-8
decision for the luminosity (made to follow a kick that already renormalized),
and the suite pinned the two families apart on purpose. The owner, asked which
one the framework means, ruled on 2026-11-28: the weak-strong one is the
physical one, and the strong-strong task should be consistent with it.

## 1. What changed

- **`LongitudinalSlices` carries the whole count.** A new field `total::Int`,
  the beam's macroparticle count with the dead included (the representation's
  length across the ranks, `Beam.n_global`), beside `live`, which stays for
  the refusals (an all-dead beam cannot be sliced) and for the shape
  statistics (slice centroids, the Dirichlet box's rms, the z statistics),
  which remain the survivors'. `_finish_longitudinal_slices` folds both counts
  in ONE exchange, so a divided collide issues the collective it always did
  there; the three CUDA slicing twins in `pic_cuda.jl` construct the same
  record.
- **The slice weights are `members / total`.** They sum to the live fraction
  when part of the beam is dead, and every kick that multiplies them (the
  soft-Gaussian's `kbb * weight`, the spectral and sliced solvers' per-slice
  scales) scales with it. PIC's `_pic_kbb1`/`_pic_kbb2` divided by the full
  count already and are untouched.
- **The default luminosity scales divide by the whole count.**
  `_strong_strong_luminosity_scales` (the soft-Gaussian, sampled form) returns
  `npart1 * npart2 / total` of the sampled beam; `_spectral_luminosity_scale`
  returns `npart1 * npart2 / (total1 * total2)`, PIC's own form with PIC's
  own counts. An explicit `luminosity_scale` on a solver bypasses both as
  before.
- **Docstrings and comments** at every site state the convention and its
  date, and what the live count still means; `GaussianPoissonSolver`'s and
  `PICPoissonSolver`'s `luminosity_scale` texts say the families now agree.
- **The suite.** The testset "Lost-particle charge semantics are pinned per
  solver family" pinned the two semantics apart; it now pins the four solver
  families together on the live fraction (the kick rms ratio of a tenth-dead
  beam to its survivors-only twin within 1e-3 of 0.9 for the soft-Gaussian,
  PIC, Gaussian-PIC and spectral solvers; the luminosity sums within 1e-4; the
  default scales at the live fraction), its bitwise Gaussian pins loosened to
  the sibling tolerances because the target's positions during the collide
  now differ between the arms by the kick difference. "Lost particles are
  dropped from every slicing method" and "Lost-particle masking agrees between
  CPU and CUDA" hold the masked weights to the survivors-only weights times
  the live fraction, summing to it, with both counts on the record; the two
  alias testsets compare `total` across methods and backends; and the MPI
  seam child (`test/mpi_seam_check.jl`), whose half-dead beam's weights
  summed to one on every rank, now holds them to the live fraction (128 of
  256) with both counts of the whole beam -- the first full gate on this
  batch stopped there, at every rank count, which is how the child's pin was
  found.
- **Records.** The todo row closed into the archive with the ruling; design
  notes `multi_process_policy.md` (the spectral scale's history) and
  `strong_beam_element.md` (S8's last sentence) updated; the lesson "Two
  families each consistent with themselves are one decision not taken" in
  `../experiences.md`.

## 2. What it means for a run

Nothing changes while nothing is lost: with every macroparticle alive the live
count is the whole count and every weight, kick and luminosity is bit for bit
what it was. Under `allow_lost_particles`, a strong-strong soft-Gaussian or
spectral run whose beam loses a fraction of its macroparticles now delivers a
kick and a luminosity smaller by that fraction, as PIC and the weak-strong
element always did; a study that held the bunch population fixed through
losses on those two solvers was relying on the renormalization and should
state so when it is repeated. The F-8 record of 2026-10-18 stands as written:
its finding (the luminosity divided by one count while the kick used another)
was real, and its fix chose the other side of the inconsistency than the
owner now did.

## 3. Measured

- **Checks on this tree** (`result/gates/split/loss_checks.log`,
  `loss_broad.log`): the five affected testsets extracted green -- the
  convention testset 15 of 15, "Lost particles are dropped from every slicing
  method" 71 of 71, "Lost-particle masking agrees between CPU and CUDA" 23 of
  23 on the RTX 4500 Ada, the slicing-method table 25 of 25 and "Slice
  geometry is bit-identical across backends" 76 of 76; the broader selection
  of 87 strong-strong testsets of `legacy.jl` extracted, 82 green and 5
  unrunnable outside the suite for the test-only `Logging` dependency, one of
  which, "Lost particles cannot influence a strong-strong collision", rerun
  with a logging prelude: 21 of 21 (the three corpse variants still agree,
  since the whole count is theirs alike).
- **The full gate** at CI settings, CUDA active: the first run, on the
  convention commit and the CI-502 fix (`13012cc`), stopped after 354
  testsets in "The multi-process seam runs under an MPI launcher" at every
  rank count -- the child's half-dead weights pin (`full_gate_loss.log`,
  11:32 EST), having already run the examples testset with the seed
  directory cleared, 25 of 25; the second, on the batch's final tree
  `8ae87e0` with that pin moved to the live fraction: green, 530 testsets,
  163,779 assertions, exit 0, 101 min 22 s (11:45:55 to 13:27:17 EST on
  2026-11-28; `full_gate_loss2.log`), the RTX 4500 Ada active, no lane skip.

## 4. Not verified, and open

- A divided run with dead particles was not measured here beyond the suite's
  two-rank harness arm (`half_dead_sliced=true`), which the gate runs; the
  single exchange that now folds both counts is the same collective the
  slicing issued before, so the collective-count pins hold by construction.
- The 2026-10-18 F-8 measurement (L/L0 = 0.49976 with half the sampled beam
  dead) is now the expected behaviour and was not re-measured at that size;
  the suite's tenth-dead pins carry the claim.

## 5. Riding this batch: the fix of CI run 502

The push of the derived-scale batch (`46fbd6d`) went red on CI while this
batch was being built: the examples testset's leftover tripwire named the
machine-description example's snapshot file,
`result/123456789/weak_strong_machine_description.machine.toml`, written
beside the artifact and declared on a `snapshot = ` line the cleanup does not
read (`weak_strong_machine_description_example_2026_11_27.md`, section 8).
Reproduced in a fresh worktree of `46fbd6d` under CI's conditions (Julia
1.12.7, the GPU hidden, an empty `result/`): the testset failed 2 of 23 with
TWO leftovers, that file and `123456789/pic_hcc.machine.toml`, the
strong-strong example's snapshot, which had passed every CI run since
2026-11-25 only because an earlier testset of the suite writes it before the
examples testset lists the directory, plus the seed directory left standing
(`ci_repro_examples.log`). The fix: the testset collects `machine snapshot =
<path>` declarations beside `artifact = ` ones (the line the strong-strong
example already printed; the machine-description example prints it now) and
removes those files too. On the fixed tree with the seed directory cleared,
the testset passes 25 of 25 in 13 min 03 s (`examples_green.log`; two more
assertions, one per declared snapshot). The local gates had passed because
the file already existed in `result/123456789/` from the day's manual runs
(the lesson "A leftover tripwire compares against what is already there" in
`../experiences.md`).

## 6. Files

`src/tasks/strongstrong/slicing.jl`, `src/tasks/strongstrong/spectral.jl`,
`src/tasks/strongstrong/pic_cuda.jl`, `src/tasks/strongstrong/interface.jl`,
`test/suite/legacy.jl` (the convention pins and the examples testset's snapshot declarations),
`examples/weak_strong_machine_description.jl` (the `machine snapshot = ` line),
`docs/history/weak_strong_machine_description_example_2026_11_27.md` (addendum 8), `docs/design/multi_process_policy.md`,
`docs/design/strong_beam_element.md`, `docs/todo.md`,
`docs/history/todo_ledger_archive.md`, `docs/experiences.md`, `docs/README.md`.

## 7. Addendum, 2026-11-28: CI run 503 and the collide's cost

CI run 503 (id 46180507364), on this batch's final tree `c596395` with the
CI-502 fix of section 5, is green: success, 2026-11-28T19:18:50Z to
2026-11-28T20:36:52Z, 78 min 2 s, read from the public `actions/runs` API by
`result/gates/split/ci_watch_loss.sh` (its log beside it, untracked). The
owner's standing word for this batch was "push after the gate green", and the
push went out on the record commit; the CI result arrived in time for the
housekeeping touch of the same evening (`todo_ledger_archive.md`, "The
2026-11-28 housekeeping touch").

The owner asked whether the two batches cost tracking time; the weak-strong
measurement is addendum 6 of `strong_beam_derived_scales_2026_11_28.md`, the
strong-strong one is here (`result/gates/split/perf/ss_before.log` and
`ss_after.log`, untracked). Nothing per slice pair changed: the slicing folds
a two-entry vector where it folded one count, in the same exchange, and
divides the weights by `total` where it divided by `live`; the CUDA twins'
whole count is `_mp_global_count`, the serial passthrough under the one
backend that runs them (`backend_type(::MultiProcessExecutionPolicy)` is the
CPU threads backend, so a CUDA collide is never divided and no collective was
added). Measured with `profiling/benchmark_collide_cpu.jl` at its iteration
point (PIC, 640,000 electrons against 256,000 protons, 15 slices, grid 128,
16 threads, three timed collides after the warm-up), the baseline `81e268e`
in a detached worktree against `c596395`, one process per arm:

| arm | collide, median | min | max | alloc | luminosity | digest |
|---|---|---|---|---|---|---|
| before, `81e268e` | 1.1553 s | 1.1289 s | 1.1600 s | 0.068 GiB | 1.0256189506784735e30 | `0xab6d9ab8486b414e` |
| after, `c596395` | 1.1986 s | 1.1109 s | 1.2966 s | 0.068 GiB | 1.0256189506784735e30 | `0xab6d9ab8486b414e` |

The medians differ by less than either arm's own spread (the after arm's
first collide carried a 2.3% GC pause), the minima favour the after arm by
1.6%, and the luminosity and the digest are identical: with no particle dead,
`total` is `live` and every number is the same bit. Not measured: the
soft-Gaussian and spectral solvers' collide time (their scale is one division
per collide), a divided collide, and a collide with dead particles, whose
numbers this batch changed on purpose.
