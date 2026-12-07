# Plan step 5b: CI run 515's red and the leftovers of plan steps 4 and 5 (2026-12-06)

**Status (2026-12-07): done; the full gate is recorded in section 5.** Plan step 5b of the owner's decisions of 2026-12-04/05
([record](owner_decisions_2026_12_05.md)), carried out under the handoff the owner approved on
2026-12-06 in one interview (`../HANDOFF.md`, section 8): CI run 515's red first, then the row
"Plan step 4's leftovers" (`../todo.md`), items (a)-(v) less the closed (c) and (d)'s Green code,
with (r)-(u) all carried out (the owner's answer). The setup the owner chose: the coordinator makes
the CI 515 fix first, since it shares the driver's files with item (q), and hands every unit that
commit as its base; then four worktree units by area; then an independent review.

Probes, logs and unit reports are kept untracked under `result/plan5b_2026_12_06/` (the owner's
usefulness rule of 2026-09-15); every number below is quoted with its source there.

## 1. CI run 515 and item (q): the kernel's parent watch

**What was red.** CI run 515 (id 47706628554, on `a3f48a1`, 2026-12-06T22:26Z), shard 5 (job
146262540169): `core.jl` failed after 4.9 min in "The parallel gate's driver reports a failing, a
crashed, a hung and a missing worker, and every testset not run exactly once", at
`test/suite/core.jl:1219` of that tree:

    Expression: timedwait(() -> gone(lpid), 30.0; pollint = 0.2) === :ok
     Evaluated: timed_out === ok

the self-test's worker that never yields (standing in for one loading its packages), its parent
shell killed, was still alive 30 s later. The testset took 53.5 s against 20.2 s locally, which is
the 30 s wait run out. The join's four violations follow from it (`core.jl` ended failed; units 21-23
not run, unit 22 a top-level block with no title). The public check-run annotations named the testset
but not the assertion; the owner downloaded the job log (`result/plan5b_2026_12_06/ci515/`,
`shard5_job146262540169.log`; an excerpt in `evidence/`).

**What the watch did.** `pw_worker_parent_watch` asked the kernel for SIGTERM on the parent's death
(`prctl(PR_SET_PDEATHSIG)`); `pw_worker_housekeeping` withdrew it after the loads. Julia 1.12.7's
signal listener (`src/signals-unix.c`) answers a first SIGTERM with a graceful exit on thread 0: a
backtrace of every thread, then the exit hooks and the event loop's teardown; it waits up to 30 s to
suspend thread 0 before it raises the signal itself, and its own comment says the exit "can get stuck
if it happens at an unfortunate spot in thread 0"; only a second exit request forces it. The kernel
sends the parent-death signal once.

**Not reproduced idle.** The probe (`result/plan5b_2026_12_06/ci515/evidence/probe_pdeathsig.jl`,
the self-test's load case timed from the parent's death to the worker's exit) on the unfixed
driver: 0.12 to 0.15 s (4 runs each,
Julia 1.12.4 and 1.12.7, CI's version, with `Pkg.test`'s flags, idle 128-core host); 0.1 to 0.3 s in
30 runs pinned to 4 CPUs beside 4 spinning shells. Under the load of four units the graceful exit
stalled here too (the first form, below). The fix does not depend on which of Julia's two delays
(the 30 s suspension fallback, a stall) the runner met.

**The fix** (`test/parallel_driver.jl`), with item (q) (the owner's answer of 2026-12-06 to plan step
4's question 10, "keep the parent watch for the worker's whole life, with the exit hook that stops
child process groups"), moved from the test-infrastructure unit to the coordinator because it changes
the same two functions. It took two forms:
- **First form** (`93ecfd4`): SIGKILL during the loads; after them SIGTERM for the rest of the
  worker's life and an exit hook (`_pw_orphan_exit`) that, with the parent gone, stopped the worker's
  process groups. Under the load of four units on this host (unit E's `only=lattice_machine` run, its
  worker log `/tmp/claude-octopus-plan5b/E/tmp/octopus_parallel_gate_JUOYA8/02_core/log.txt`) the
  self-test's whole-life worker, its parent killed, printed Julia's "signal 15: Terminated" backtrace,
  then slept with its main thread in a futex wait (`/proc`: state S, `wchan futex_wait_queue`, no
  signal pending) and never reached the hook: still there after 120 s, its child with it. The
  graceful exit stalls on this host too, before the exit hooks.
- **Second form** (this batch's later commit): the kernel's signal is **SIGKILL for the worker's
  whole life** (`pw_worker_parent_watch`, before the loads; the housekeeping no longer changes it).
  The children are the **group watch**'s (`_pw_start_group_watch`, started by the housekeeping after
  the loads): a POSIX shell process in a session of its own that reads `/proc/<pid>/stat` of the
  worker and the parent once a second and, once the parent is gone, sends SIGKILL to the worker's
  process group, where the worker's children run (no suite file starts one in a group of its own; the
  driver's self-test is the one exception). An MPI launch's `mpiexec` is in it; MPICH's hydra runs
  its proxy and the ranks in sessions of their own and the proxy SIGKILLs them once `mpiexec` dies,
  within a second, ranks that ignore SIGTERM included (measured by the review, lead R2-1); a launcher
  that does not is not covered. The watch reads each pid's state and start time, so a reused pid is
  not taken for the process it watches (R2-4). With the parent alive the
  watch only follows the worker out, so what a worker leaves at an ordinary exit stays for the
  parent's leftover sweep to stop and report; in its own session the watch is not counted there. No
  Julia code is in the path. The owner's wording named an exit hook; the measurement above is why the
  mechanism is a separate process instead. The housekeeping task's own check stays, the watch off
  Linux.
- A unit with no literal title is named by its kind in the exactly-once violations (`core.jl unit 22
  (a block with no literal title)`, where run 515's join printed `""`).

**Loud next time.** `.github/ci_core_report.sh` emits a "Failed assertions (the first three)"
annotation (each `Test Failed at` / `Error During Test at` block to its stack trace, paths cut to the
repository's); on run 515's log it names `test/suite/core.jl:1219`, the expression and its value. A
self-test wait that times out prints the process's `/proc` state (signal masks, threads) and its log.

**Red, then green** (the self-test extracted; logs under `result/plan5b_2026_12_06/ci515/`): against
the unfixed driver (`a3f48a1`, with only the reader `_pw_parent_death_signal_now` appended) 7 failed:
the loading worker outlived its parent past 30 s (an exit hook that never returns stands in for the
stalled graceful exit), the kernel held signal 15 during the load and 0 after it, a worker spinning
after its loads outlived its parent past 120 s with its children, and the unnamed block's label. The
first form passed 58 alone and stalled under load as above. The second form: 59 passed alone and 59 in
each of four concurrent runs (load average 4 to 7), the whole-life worker gone at once and its child
and the group watch within the next second; a worker ending with its parent alive leaves its child and
its watch follows it out; no watch or child left behind afterwards.

**Documents.** `docs/design/testing_lanes.md` section 6 (the worker's watch), `test/runtests.jl`'s
comments, the lesson "Julia's first SIGTERM is a graceful exit that can stall; a kernel watch that
must stop uses SIGKILL" (`docs/experiences.md`).

## 2. The four units

Four units in agent worktrees at high effort, each fast-forwarded to `93ecfd4` (the CI 515 fix's first
form) and running Julia through a wrapper that puts its compiled images in a depot of its own
(`result/plan5b_2026_12_06/bin/jl-<unit>`), so no unit's compile could delete an image another's
suite run had mapped (the lesson "A recompile anywhere during a suite run can delete the image its
workers mapped"); no image was lost. Each was integrated as `git diff 93ecfd4` of its worktree, in its
own commit; the four applied with no conflict (A, S and T shared `src/contracts/Contracts.jl`,
`src/tasks/strongstrong/interface.jl`, `validation/README.md` and the census, in distinct hunks).

**Unit T, test infrastructure and sweeps** (`8ee7c9b`; items (g), (h), (i), (j), (v); (f)'s survey):
- (g) `test/run_extracted_testsets.jl` reads `test/runtests.jl`'s top-level `using`/`import` lines
  through the parser and evaluates them, naming those its environment cannot resolve (ForwardDiff,
  MPICH_jll). Red on `93ecfd4`: two lattice blocks errored with `UndefVarError: Logging`; green after.
- (h) `docs/theory/gaussian_longitudinal_slicing.md`: the hadron N_s = 15 cell reads 3.9e-6 (the script
  prints 3.859e-6); every other cell of section 7.1 re-checked against the same run; the caveat on the
  N_s = 1, 4, 11 cells and "falls below at N_s = 4" (4.09e-5 against 3.88e-5: level at 4, below from 5)
  corrected.
- (i) The census selects its 44 suite blocks by title through the parser and holds them against the
  parser's route-calling blocks: the selection is the old one; red by name on a synthetic renamed and
  a synthetic new block; 8875 rows, 0 mismatches.
- (j) `least_allocated(f; setup)` runs `setup` before each reading outside the window; the recorder pin
  reads the least of three fresh recorders and the suite's one host-side exemption ends. Red on the
  original defect re-injected (no `sizehint!`): 1568 bytes, the defect's own figure.
- (v) `validation/README.md`: at the default (cached) `:node`, pic_option_consistency's node-versus-base
  luminosity 7.4e-4 -> 8.0e-4 (7.4e-4 with the cache off), coordinates 1.6e-2 -> 5.6e-3 sigma, no
  dropped particle; CPU/CUDA node agreement 3.4e-15. slice_interpolation_emittance_growth's arm G over
  four seeds: electron eps_y growth 7.88e-5 cached against 8.58e-5 for arm A (slice pair, cached),
  -8.1 % (t = -2.2), and 1.026e-4 uncached (+19.5 %), 15 particles dropped against 4,387. One uncached
  run of arm A (seed 1) grew 14 % faster than its cached twin: holding the mesh across turns, not the
  node geometry, looks like the lever (section 6).
- (f) The survey: 80 Bool keyword slots on 40 public callables, 14 refused by name, 65 with Julia's
  unnamed "non-boolean used in boolean context", 1 not probed; the element kinds' Bool parameters store
  a Symbol and fail only at compile, and read `1` as `true`. Applied in section 3.

**Unit A, analysis and beam** (`52960ea`; items (k), (l)):
- (k) **Withdrawn after the review** (section 4, `d3d0a87`); as it landed: one predicate, `_zero_graph_admitted` (`src/analysis/dispersion_routes.jl`): the cap 1 unchanged;
  below it a converged route is refused once its floor reaches the zero graph's own residual
  ||M_rl||_F, **unless the map's own unamplified floor c_inv eps max(1, ||M||_F) also admits the zero
  graph**. The exemption is the unit's reading of the owner's answer 2, measured before the rule was
  written: the floor is absolute, so the literal rule refuses every route of every map with M_rl = 0;
  over the census's five families (12735 route rows) it would refuse 25 valid `:none` rows inside
  `analyze` in three suite blocks. With the exemption no row inside `analyze` is newly refused; red on
  `93ecfd4` (the zero graph certified at floor 0.5 with ||M_rl||_F = 0.155), green after; the
  vacuous-floor block pins the new edge (0.99 of the cap, refused on its fixture). On a map of
  dispersion 2.5e-12 m the rule refuses 2 of 5 routes whose eta is right to 15 digits (section 6).
  `_dispersion_to_graph`, uncalled, deleted; the census calls the predicate.
- (l) `beta`, `alpha`, `emit`, `cutoff`, `rng_id`, `rng` are entries of
  `beam_initialization_option_schema`, each recorded in the `:beam_initialization` receipt as the draw
  used it (`rng_id` the stream drawn, `requested_rng_id` beside it; an inactive class `nothing`), each
  with an effectiveness probe at the Gaussian draw (oracles to 16 eps); the default cutoff 5 one const.
  `validate(PublicConfigurationEffectivenessContract())` passed with CUDA active. Red on `93ecfd4`: no
  `beta` in the receipt.

**Unit E, elements and lattice** (`87ff2f9`; items (a), (b), (m), (n), (o)):
- (a) `_PLACEMENT_OVERRIDE_GUARDS` (`src/elements/beam_line.jl`), one guard list that `entry.k = v`,
  `with_overrides` (its prefix restored), the snapshot reader (located) and the `LineEntry` constructor
  (the stray-key rule there too) all run; 19 of the tripwire's 46 assertions red on `93ecfd4`; found on
  the way: the reader accepted a member `k1` override, now refused at its location. The declared-key
  rule stays route-specific (section 6).
- (b) The class form's `reference` replaces the template's stored reference keys (the class form's
  rule R11: a keyword that spells stored keys replaces them); `_class_form_reference_keys` per kind,
  a registry-derived tripwire.
- (m) The PTC finite-length cavities' physical-input form takes `gamma0` from the executing beam's
  reference, bit for bit the explicit-`gamma0` run at two references under `execute!`; refused by name
  downstream of an accelerating cavity and beside a `ReferenceRamp`, where it would keep a stale
  reference (`src/tasks/Tasks.jl`, `src/tasks/ReferenceRamp.jl`).
- (n) The patch's own `convention` judged from the misalignment's one table at construction and on
  every door; a String is refused (it was converted).
- (o) `_NotGiven`/`_NOT_GIVEN`/`_given` (`src/knowledge/Knowledge.jl`), one presence marker:
  `LumpedRadSpec(; sigma = nothing)` and `GaussianStrongBeamSpec(; mean = nothing, hvoffset = nothing)`
  refused; the cavities' private `_UNGIVEN` folded in. The Gaussian's four slice-offset keywords of
  kept stored keys still take `nothing` (section 6). The same hole in `Beam` and `TrackingTask`: section 3.

**Unit S, strong-strong and CUDA** (`b76d357`; items (d)'s rest, (e), (p), (r), (s), (t), (u)):
- (u)+(s) The cache's internal names say what they serve (`_PICGreenCache`, `_pic_cached_green!`,
  `_CUDAPICGreenCache`, `mesh_green_cache`, ...); the CUDA PIC routes lost the positional `green_cache`
  that was always `nothing`, with its three helpers and a fourth on the path
  (`_cuda_pic_cached_interaction_grids`); a parser tripwire, red on `93ecfd4`.
- (t) Both CPU cache routes ask `_pic_green_cache_of`: a cache of another element type is a loud
  internal error (the slice-pair and source-slice routes ran silently uncached).
- (r) `StrongStrongPICBackendConsistencyContract(interaction_grid = :node)` contracts the node cache on
  both CUDA node routes: histories (22, 24, 2) on both backends, 24 entries each, global relative error
  1.2e-15; `:source_slice` refused by name before the CUDA gate; under `:node` with `:sequential` the
  contract builds its solver with `cuda_async = false` (section 6).
- (p) The Gaussian-PIC `:cuda_pic_algorithm` receipt records its route only; `:pic_pair_schedule`
  carries `device`.
- (d) The launch-config contract's expected flags from `_cuda_pic_route`; the coverage cap 256 in one
  function, `_cuda_coverage_blocks` (`src/track/phase6d_track.jl`), called by the moment observer and
  the soft-Gaussian moment launch; two parser tripwires, red on the base tree.
- (e)(3) A `:lattice` aspect ratio beyond its box refused by name where the mesh is sized (an
  unlocated `InexactError` before). (e)(2) measured and documented: an explicit Float64 kick scale runs
  Float32 beams in a Float64 working type on the CPU, 1.15x per collide, results within 2.1e-7. (e)(1)
  the one-rank slice-aligned headers, spectral and PIC, state the Float32 agreement (2.6e-7, 3.1e-7),
  pinned at 1e-6 in `test/suite/mpi.jl`.

## 3. The cross-cutting sweeps (unit F)

After the four units merged, one unit at high effort on the merged tree (`b76d357`), since items (f)
and (o)'s rest touch every area (`2b096fd`):
- (f) `_require_bool(owner, name, value)` (`src/knowledge/Knowledge.jl`), the one named check of a
  Bool keyword: 59 public keyword slots dropped their `::Bool` annotation (Julia 1.12 lowers it to a
  boolean test and answers a wrong type with the unnamed "non-boolean used in boolean context"; a
  `Union{Nothing,Bool}` annotation, by contrast, is named) and call it before anything is built;
  StrongStrongTask's `record_turn_times` is untyped with `nothing` for "not given"; the seven
  hand-written checks call it (`_validated_loss_report` deleted). The element kinds' flags (29 slots:
  the fringe flags, `is_damping`, ...) are judged at construction and on `spec.key = v`
  (`_check_bool_param`), knob expressions passing; they stored a Symbol and failed only at compile. A
  tripwire (`contracts_metadata.jl`) derives the Bool keywords through the parser and the schemas and
  requires each, given a Symbol, to throw an `ArgumentError` naming it: red on `b76d357` (48 of 59
  slots unnamed, all 29 flags accepting a Symbol) and on a synthetic module; green after.
- (o) `_NOT_GIVEN` as the default of the removed keywords unit E listed (`Beam`'s `sigma` and
  `seed`; `TrackingTask`'s `actions` and `observers`) and of ten more the unit's census of retired
  keywords found (`TrackingTask` `seed`, `loss_log`, `luminosity`; `StrongStrongTask` `seed`,
  `luminosity_path`, `luminosity_append`, `luminosity`; `BPMObserver` `path`, `capacity`;
  `MomentObserver` `capacity`): presence refused by name, the messages naming the keyword.
- The cache's prose: 23 sentences say "the mesh Green cache" where they meant the cache in general;
  those about the `:slice_pair` grid's own cache kept.

## 4. The independent review and its fixes

Two reviewers at xhigh, read-only in worktrees of their own, from the code against the requirements (the
leftovers row, the owner's answers, the handoff's section 8): R1 on units E and A (`87ff2f9`,
`52960ea`), R2 on the parent watch, unit T and unit S (`93ecfd4`, `b0d18ac`, `8ee7c9b`, `b76d357`);
each then took a follow-up pass on the commits that came after (unit F's `2b096fd`; the coordinator's
`d3d0a87`, `d8f6165`) and a last pass on the fix unit's commit. Leads and probes:
`result/plan5b_2026_12_06/reviews/R1_leads.md`, `R2_leads.md`, beside the units' reports.

**Item (k) withdrawn** (R1-1, R1-2; `d3d0a87`). Unit A's predicate refused every route, the primary
included, of a valid dispersion-suppressed point: block betas 20 / 5 / 300, dispersion 1e-11 and
1e-10 m, eta unavailable under the default strict analysis, while the same map at 1e-12 m (exempt) and
1e-9 m (judged) was certified; on `a3f48a1` all five routes were certified there. And on a
dispersion-free map the exemption still certified a wrong graph (0.25 m) at floor 0.5, the vacuity the
owner's answer meant to close. The literal rule refuses every dispersion-free map. No reading tried
holds without a scale below which a floor is negligible, a new constant in the acceptance semantics:
the owner's decision (section 6). `_zero_graph_admitted` stays the one predicate the kernel and the
census use, its verdict the cap alone (R2 confirmed: the acceptance and the message of `a3f48a1`
exactly, over a floor sweep); a regression block holds maps with zero, roundoff and suppressed
dispersion (1e-12 to 1e-9 m) certified with eta linear in the dispersion (rtol 1e-8): red under unit
A's predicate (4 failures), green after. `_dispersion_to_graph` stays deleted.

**Fixed by the coordinator:**
- R2-5 (defect; `d3d0a87`): the census refuses to run when a route-calling suite block is not in its
  title list, but only when someone runs it, and the batch's new block was missing; a suite testset
  now evaluates the census's own selection definitions (parsed from the file into a sandbox module,
  since loading the file installs its recorder) in every gate: red on the committed list, naming the
  block, and on a synthetic block; R2-14 (it reads documented definitions too, `ea3fda6`).
- R2-1 (doc), R2-2 and R2-8 (gaps), R2-4, R2-7, R2-10, R2-11 (nits) on the parent watch and the CI
  script (`d8f6165`, `ea3fda6`): the MPI stop stated as measured (hydra's proxy SIGKILLs the ranks,
  which run in sessions of their own, within a second of `mpiexec`'s death); the housekeeping case
  stops the group watch first so it tests the housekeeping's own stop (red with that stop disabled);
  the watch's own group and session asserted; the watch keyed by each pid's start time (field 22,
  after the last ")"), the pattern quoted for ksh93, the parent read first; an indented
  `Stacktrace:` ends an `Error During Test` block. R2-13: the regression block pins eta's value.

**Fixed by the fix unit** (one unit at high effort on `2b096fd`, `9386c1d`), each red on its base:
- R1-3 (defect): a stored `nothing` on a cavity's reference key (PTC `gamma0`; the thin cavities' `e0`,
  `gamma0`, `mc2`, `charge`, older) passed every door and died at compile with an unnamed
  `MethodError`; it reads as absent on every route now, the schema's documented default (the
  physical-input form); the constructor keyword `gamma0 = nothing` stays refused (section 6).
- R1-9 (defect): the class form's `reference = nothing` dropped the template's stored reference, a
  cavity declared at gamma0 = 5 silently taking the beam's; only a `ReferenceParticle` replaces them.
- R1-10 (defect): the flag check was not a placement guard, so `entry.bend_fringe = "yes"` was written
  by `machine_toml` and refused by `parse_machine` on the same file; it is the sixth member of
  `_PLACEMENT_OVERRIDE_GUARDS`, and the override writer runs the element writer's class rule.
- R2-6 (defect): unit S's cache-type error fired on a valid configuration (Float32 beams, one explicit
  Float64 kick scale, the other derived); both scales now take the collide's working type, so both
  directions are cached in one type: equal bit for bit to both scales explicit, and at growth 0 to
  `green_cache = false`. Measured on the way: on a coarse fixture (256 particles, grid 16) the cached
  and uncached runs at the default growth differ by up to 0.70 of the coordinates' rms, identical with
  both scales derived: the cache's larger mesh at a coarse grid, not the fix.
- F-1: unit F's flag check refused the floats 0.0 and 1.0, which `Bool(v)` accepted; restored pending
  the owner's decision (a Real equal to 0 or 1 accepted, 2.0 and 0.5 refused by name).
- R1-6, R1-7, R1-11, R1-12 (`cavity_totalpath` Bool only at the door and the compile), R1-13, R2-9 (the
  contract's `cuda_route` is the route that ran), R1-8's comment.

**The last pass on the fix unit's commit:** R2 found the strong-strong part right (R2-6 over Float32 and
Float64 beams, scales derived, explicit and mixed, CPU threads and a one-rank multi-process policy: the
one rank matches bit for bit in every Float64 case and for Float32 with derived scales, the other
Float32 cases within 3.7e-7 under the 1e-6 pin; CUDA untouched; R2-9 on the GPU); R2-15, a nit (the
contract's audit around its CUDA leg keeps that leg's receipts from a caller's own audit; no caller in
`src/` nests one), recorded. R1 found R1-3 to R1-11 closed and one defect, **R1-14**: the absent
reading let an override `gamma0 = nothing` move a cavity declared at 5.0 to the beam's reference (3.2)
without a word, through the snapshot too. Fixed by the coordinator (`53120ce`): a `nothing` written
over a reference key the spec stores is refused by name on every door (`_refuse_masking_reference_key`,
`spec.k = v`, `set_param!`, and `_guard_reference_mask`, the seventh placement guard); where nothing is
stored it still reads as absent. Red on `9386c1d`'s sources (49 and 5 failures), green after. R1-15 (a
flag of 1 or 1.0 builds and tracks but the snapshot writers refuse it, so a `RunArtifact` only warns
and records no machine digest) belongs to the owner's 0/1 question (section 6).

**Not fixed, carried:** R1-4 and R1-5 (pre-existing: the PTC cavities are outside the reference-chain
validator and the ramp's cavity checks; unit E's question, section 6); R2-3 (the group watch has not
run under dash on this host; CI's run is its first).

## 5. The gate

The full gate in its parallel form, CUDA active (`julia --project=. --threads=4 -e 'using Pkg;
Pkg.test(julia_args=["--threads=4"])'`), on `c979cc5` (tree `53b3e99`, clean), this host (an NVIDIA RTX
4500 Ada, no other GPU job, no agent running), 2026-12-07 04:22:09 to 04:46:38 UTC: 28 suite files as
workers, at most 8 at a time, every worker `ok`; 737 testset units each once, no exactly-once violation;
170,140 passes, 0 failed, 0 errored, 1 broken (`lattice_machine.jl`'s standing mark, the ForwardDiff branch
this environment does not carry); the CUDA validation arm's 24 scripts and the MPI seam's six launches ran;
"The run left every package image this process mapped in place" green in every worker; wall 23.1 min; exit
0, "Testing Octopus tests passed". Log: `result/plan5b_2026_12_06/gates/full_gate_c979cc5.log`. The
checkpoints before it (each unit's `only=` runs, the extracted blocks, the coordinator's `only=core` runs)
are in the sections above and the units' reports. The markdown-only commit carrying this record, the
ledger and the next handoff passed the fast lane on its own tree before the push (section 8).

## 6. Questions for the owner (the next handoff asks them)

Physics and numerics:
1. **The zero graph below the cap (item (k), reopened).** The literal rule refuses every route of every
   dispersion-free map; an exemption by the map's own unamplified floor refuses a valid
   dispersion-suppressed point (1e-11 to 1e-10 m) and still certifies a wrong graph on a
   dispersion-free map (section 4). A rule that holds needs a scale below which a floor is negligible,
   e.g. refuse once the floor reaches `max(||M_rl||_F, tau)`, or certify the graph with the floor as its
   stated error. Which, and which `tau`? (Unit A also asks whether the floor should become relative.)
2. **The cross-turn Green cache's effect on emittance growth** (unit T, section 2): over four seeds at 600
   turns the cached `:node` arm's electron eps_y growth is 8.1 % below the slice-pair arm, the uncached
   one 19.5 % above it (and 4,387 particles dropped against 15); one uncached slice-pair run is 14 % above
   its cached twin. A mesh held across turns looks like the lever. Which is closer to the physical
   growth? A convergence study (grid, particles, the cache's growth) would say; does it warrant a node
   row in the slice-interpolation theory note's section 11, and does it revise the 2026-11-05 two-solve
   node assessment (made without the cache)?
3. **Float32 beams under an explicit Float64 kick scale** (unit S): the CPU collide runs them in Float64
   (1.15x per collide, results within 2.1e-7 of the Float32 run). Keep, or convert the scales to the
   beams' type as the CUDA collide does (which would also make the one-rank slice-aligned collide bitwise
   for them)? And should the spectral protocol carry its planes in Float64 (bitwise one-rank Float32 at
   twice the plane bytes)?
4. **The `:lattice` Green's aspect bound** (unit S): refused where the box can no longer be sized (ratio
   about 1.15e18); the kernel is measured to 25. Keep the construction bound or refuse earlier at an
   accuracy bound?

Interfaces:
5. **Element flags given 0 or 1** (units T and F): `bend_fringe = 1` (or 1.0) reads as `true`, as
   `Bool(v)` did; the element table's and the override's snapshot writers refuse an integer 1. Refuse
   0/1 at the door too, or accept them everywhere and write them as Bool?
6. **A stored `nothing` on a cavity's reference key reads as absent** (the fix unit, R1-3): an override
   `gamma0 = nothing` turns a declared PTC cavity into the form that takes the beam's reference, while
   the constructor keyword `gamma0 = nothing` is refused. Keep that split?
7. **The PTC finite-length cavities outside the reference-chain checks** (unit E; review leads R1-4,
   R1-5, pre-existing): a declared PTC `gamma0` downstream of an accelerating cavity or beside a
   `ReferenceRamp` is not checked (the thin ring cavity is refused in both). Refuse a plain `gamma0`
   there, or re-prepare the PTC kinds as the thin cavities are?
8. **The Gaussian strong beam's four slice-offset keywords** (unit E): removed keywords of kept stored
   keys, so `nothing` passes (the constructor stores it; the registry's round trip relies on it). Keep,
   or make them strict and stop storing the four `nothing` keys (which moves every snapshot's Gaussian
   table)?
9. **The declared-key rule of a placement override** (unit E): the one guard kept route-specific; in
   place a key the spec stores out of schema may be overridden, `with_overrides` and the reader refuse
   it. Unify, and on which side?
10. **The PIC contract under `:node` with `:sequential`** (unit S): it builds its solver with
    `cuda_async = false`, the one sequential CUDA route that reads node meshes. Accept, or expose the
    CUDA flags on the contract?
11. **The census** (unit T): add the contract-driven block "4b-B registry, description, snapshot lines,
    the real validate" (it reaches `analyze` only through `validate`) with an allow-list entry?

## 7. Amendments to frozen design notes

Recorded here rather than edited into their bodies (add, never rewrite):
- `design/beam_initialization.md`, the schema step ("Add `beam_initialization_option_schema()` for the
  five new keywords ... Keep legacy optics metadata outside this bounded feature"): since plan step 5b
  the schema enumerates eleven keys in three classes, the bounded and grid class, the Gaussian class
  (`beta`, `alpha`, `emit`, `cutoff`) and the RNG class (`rng_id`, `rng`), each recorded in the
  `:beam_initialization` receipt as the draw used it (the owner's answer 3 of 2026-12-06).
- `design/multi_process_policy.md`, the divided option route: "the slice-pair Green cache's reuse
  decisions" is the mesh Green cache's (the cache serves every interaction grid since plan step 5).
- `design/testing_lanes.md`, section 6, the worker's parent watch, edited in place (a living section the
  parallel gate's stages have amended).

## 8. Ledger

- `docs/todo.md`: the row "Plan step 4's leftovers: review and unit leads" closed into the archive; the
  row "Plan step 5b's questions for the owner" opened (section 6, with the two observations recorded, not
  asked: the group watch's first dash run is CI's, R2-3; the contract's nested audit, R2-15); the plan of
  record's step (5b) done; the latest-closure line.
- `docs/history/todo_ledger_archive.md`: a dated note with the closed row as it stood, and CI run 515
  (red; its cause and fix in section 1).
- `docs/README.md`: the index entry for this record. `docs/HANDOFF.md`: the plan step 6 handoff (the
  consumed plan step 5b handoff copied to `result/handoff/`).
- `docs/experiences.md`: seven lessons ("A threshold rule is tried at the regimes it borders, not only on
  the census's rows"; "A cache that holds the mesh across turns is a physics change, not only a speed-up";
  "A check that runs only when its script runs is not a gate's check"; "A derivation keyed on the feature
  a fix removes goes blind to the fix"; "A bitwise claim names its precisions"; "A writer must refuse
  what its own reader refuses"; "Units in depots of their own can compile while others run suites"),
  the CI run 515 lesson ("Julia's first SIGTERM is a graceful exit that can stall; a kernel watch that
  must stop uses SIGKILL"), and the typed-keyword lesson's closing sentence.
- The push: authorized at the session's interview once the gate was green; the CI run of the pushed
  `main` is the next session's to read and record (the owner's word, 2026-12-07).

## 9. Not verified

- The group watch under dash, CI's `/bin/sh`: this host has none; bash, `bash --posix` and ksh93 ran it
  (the review), and dash's source was read for `kill -KILL -<group>`, `set --` and `${20}`. CI's run of
  the pushed tree is its first dash run.
- CI run 515's own cause on the runner: not reproduced idle here; the fix does not depend on it.
- The CPU-only CI arm runs none of the CUDA testsets; the gate above ran them on this host's GPU.
- The validation scripts' other numbers beyond the two re-run in item (v), and the examples and MPI
  scripts whose prose alone changed (the gate's example and MPI arms ran them).
- Commit `c979cc5`'s message went through `git commit -m`, not `-F <file>` (`AGENTS.md`, "Definition of
  Done"); its text needed no quoting, and amending a commit is a history rewrite the session was not
  authorized for. Every other commit of the batch used `-F`.
