# Plan step 4: the hygiene batch and the Twiss tolerances (2026-12-06)

**Status (2026-12-06): done; the full gate is recorded in section 5.** Plan step 4 of the owner's decisions of 2026-12-04/05
([record](owner_decisions_2026_12_05.md), decisions 14 and 18), carried out under the handoff the
owner approved on 2026-12-06 in one interview (`../HANDOFF.md`, section 8; committed as `a4a4ea6`).
The owner's answers widened the batch by four `todo.md` rows (the stored forms of the removed
spellings refused everywhere; `Beam`'s explicit `rng` a supported convenience; the PTC cavities on
decision 4's rule; the parallel gate's stage 2 follow-ups) and settled decision 14's open point: the
invariance cap moves to 1 whatever the measurement finds, and the valid cases it then refuses are
listed here (section 1, unit C). Six implementation units in worktrees, one integrator, an
independent neighbour review in two halves, one fix commit for its leads, one gate (section 5).

Commits on `main` over `c3b1034`: the approval `a4a4ea6`; the units `ce33f60` (D), `85e5169` (C),
`7269f76` (B1), `a84542d` (B2), `4aee3ce` (A1), `92e53a4` (A2); the integration `b89cbb6` (the PTC
`beta0` folded into the one table), `5f9bc4e` (an allocation pin through the one reader), `bc033ee`
(a docstring's numbers); the review's fixes with this record and the ledger `92e8628`; the fix of the first gate's one red assertion `6881fdd`; the gate's record (section 5) in the markdown-only commit after it.

The unit reports, red and green logs, probes and the reviewers' leads are kept untracked under
`result/plan4_2026_12_06/<unit>/` (the owner's usefulness rule of 2026-09-15); every number this
record states is quoted with its source there.

## 1. What landed

**Unit D, the test infrastructure** (`ce33f60`; the stage 2 follow-ups row, and decision 18's suite
items).
- `test/compare_gate_logs.jl` reads a summary row a warning cut after its counts when they cover
  every one of the header's Pass, Fail, Error and Broken columns, the lost Total their sum; three new
  self-check cases (one read, two refused), the new one red first. On the stage 2 logs the
  sequential gate S1 of `0ed6280` now compares equivalent to P1 and to P4 with no row read by hand
  (710 rows a side, 168,151 passes and 3 broken marks); the old and new readers agree on every other
  row of seven gate logs.
- One allocation reader, `least_allocated` (`test/suite/common.jl`, the least of three readings):
  62 of the suite's 64 `@allocated` calls go through it; two are exempt by name with their reasons
  (`_ALLOCATED_EXEMPT`: the turn-modulation recorder, which cannot be read twice; `CUDA.@allocated`,
  the device pool's counter); a parser tripwire in `core.jl` refuses any other bare site (red on a
  re-injected one). Measured beside a thread allocating 800 kB every 2 ms: 149 and 246 false reds in
  400 single readings of an allocation-free call, none under the least of three.
- A parallel worker asks the kernel to signal it when its parent dies (`pw_worker_parent_watch`,
  `prctl(PR_SET_PDEATHSIG)`, Linux) before its packages load; the housekeeping task, started after
  the loads, withdraws it. Measured first: a task's timer does not fire while the main task does not
  yield, so the housekeeping cannot watch a load (nothing flushed in 120 s, nothing stopped 30 s after
  the parent died). A real worker whose parent was killed 1.5 s in died 0.21 s later, inside `using
  Octopus`; with the unfixed driver it ran its load on.
- Fifteen section comments of the peeled files lost "land directly below this comment and nowhere
  else".
- `test/suite_minutes.tsv`: cuda column from P5 of `f478e57`, cpu column from CI run 513's join
  annotation (on the runners `mpi.jl` 16.4 -> 24.5 min, `examples_validation.jl` 5.7 -> 14.4,
  `lattice_machine.jl` 14.9 -> 21.1; the CPU split's six shards 22.8 to 24.5 table-minutes, `mpi.jl`
  alone in one).
- The element registry's save and restore is one helper whose containers are derived through the
  parser from the registering functions' source: eight hand-written restores (not five; two were
  added after batch 4b) and the stage 6 copy go through it; a tripwire compares it with what a
  registration writes (all 53 constant containers) and is red on an omitted one.
- The theory-script testset reads its sandbox's bindings through `invokelatest`: the two world-age
  warnings of every gate log are gone.
- `profiling/crab_cavity_noise_backends.jl` already exits 1 when every arm fails (`21d2cc2`,
  2026-10-20); a forced failure of every arm shows it. The ledger carried the item stale.

**Unit C, the Twiss acceptance shapes** (`85e5169`; decision 14 and F-179).
- `_REAL_CLASS_MULTIPLIER` 1 -> 3. The every-run window testset measured, on 2026-12-06, [2.95, 3.36]
  natively (accepted extreme 0.295 at L = 10, strength 3.0, seed 1, ||M||_2 = 24.6) and [2.67, 3.36]
  on the Haswell arm; rejected extreme 33.6 in both. At 3 the margins are 1.016 (accepted side) and
  1.118 natively. The testset now asserts that 3 lies in its window. Over 1666 eigenvalues of the
  identity and benchmark-map fixtures none changes class.
- `_INVARIANCE_RESIDUAL_CAP` 3 -> 1, after a committed census,
  `validation/twiss_invariance_floor_census.jl`: 12,691 route rows over the identity fixtures (1046),
  the benchmark maps (40), both Twiss contracts (535), the analyze-calling scripts and the window
  driver (2219) and 43 suite blocks (8851), 0 floor/verdict mismatches. **The valid cases with a floor
  in [1, 3), now refused by name** (the owner's answer: the cap moves regardless): one inside
  `analyze`, the projector route of the Stage 6 testset's n5b probe (the F8 coasting map perturbed by
  exp(1e-8 S H), `scaling = :none`; floor 1.063, normalized residual 9.4e-11), whose analysis verdict
  does not change (the testset stays green); and the suite's cap-edge kernel fixture (floor 2.97 at
  0.99 of the cap, derived from the constant, so it follows it). The largest valid floor anywhere else
  is 5.3e-4 inside `analyze`, 1.8e-2 among kernel rows, below 1e-8 on every benchmark map. A new
  testset refuses the zero graph (normalized residual exactly 1): red at cap 3 (`none ===
  singular_coefficient`), green at 1. The independent review reproduced the census claim from the
  driver's header (R1).
- F-179: `_dispersion_graph` refuses |h| at or below `_longitudinal_factor_floor` = c_triple eps
  max(1, ||zeta|| ||eta||), the bound the analysis already applied to h; the two hand copies of it
  call the function, and a parser tripwire holds it the one reader of c_triple (red on the unfixed
  tree). h = 2.2e-16 returned a slope of 4.5e15 silently; refused now. Valid pairs sit at least 4.8e12
  floors above it.
- K11 and `c_inv = 256` closed as undecided by any fixture the tree has, said where they live; no
  number changes.
- `validation/twiss_madx_benchmark.jl` asserts the coasting precondition of its A1 dispersion rows
  through the contract's own predicate (TW-MADX-DIGEST 391 0, exit 0, both CPU arms).
- The benchmark-maps header waits for benchmark C's next regeneration, as decided.

**Unit B1, elements and lattice** (`7269f76`).
- U31-6: one rule, `_check_misalign_convention` (the `ParamMeta` alternatives), refuses an invalid
  `misalign_convention` by name on every route, with or without an alignment error set, at compile
  too (before `_misalignment_wrap`'s aligned early return). The two `@test_broken` markers are tests;
  a validator fixture that had leaned on the inactive path (the drift liar's `:elegant`) now reports
  the refusal by name.
- The knob-valued `ref_tilt`: found already fixed by the MAD-X translation campaign (`72ecc84`), whose
  record never named the row; pinned at every consumer (19 assertions, red with the old eager read put
  back).
- A `name` override on an element placement was half-acting, not inert (the loss record took the new
  name, paths and selectors kept the old one): refused by name on every route with two working
  remedies; a line placement's `name` is closed on the snapshot and hand-built routes too.
- The ForwardDiff script-mode import goes through `_script_mode_weakdep_gate`, as Symbolics' does; a
  parser tripwire holds every `[weakdeps]` import of the module's include tree to the gate.
- The PTC finite-length `RFCavitySpec` and `CrabCavitySpec` take `gamma0` (or `reference =
  ReferenceParticle(...)`) as their one reference input; `beta0` is derived at compile and refused by
  name on every route (`_REMOVED_IN_HYGIENE_BATCH`); a reference at rest, below it or non-finite is
  refused. Every caller moved, the MAD-X translator included. The PTC comparison did not move: 616
  checks over both references, residuals identical (the translator's `ReferenceParticle` derives its
  `beta0` from `gamma0` the same way).
- `Beam`'s explicit `rng` is documented as a supported convenience (two "deprecated path" comments and
  the docstring corrected, with a test); no schema entry (owner question, section 6).

**Unit B2, the stored forms of the removed spellings** (`a84542d`; the owner's ruling of 2026-12-05:
refuse everywhere).
- One table, `_REMOVED_STORED_KEYS` (Knowledge.jl), registered beside each owner: the thin cavities'
  `beta0`, the radiation `sigma`, the Gaussian strong beam's `mean` and `hvoffset`. One message
  builder names the key and writes the replacement out; it runs at the `ElementSpec` inner
  constructor (the flexible, friendly, typed and class forms, the snapshot reader's tables,
  `resolve_knobs` rebuilds), `_reject_folded_override` (`spec.k = v`, `entry.k = v`,
  `with_overrides`), `set_param!` (which had accepted a cavity's `beta0`), a `LineEntry`'s override
  table, the snapshot reader's element tables and member overrides (at the key's location, with the
  re-export remedy; the text a run artifact embeds included), the writer and `compile_runtime`.
  `sigma`, `mean` and `hvoffset` left their kinds' schemas and their readers went.
- A tripwire derives the expected rows by reflection (the keywords the friendly constructors refuse
  with a removal stamp, 121 probes, about 11 s) and walks every route for every row: red on a dropped
  row and on an unguarded route.
- `examples/weak_strong_machine_description.toml` lost its two `{ nothing = true }` lines; the rest is
  the writer's text byte for byte. An older writer stored `is_excitation = true` beside the radiation
  sentinel `sigma = (-1, -1, -1)`, so the remedy drops both.
- The stray cavity key: the compile's rule is one function, `_rf_stray_reference_message`, run at every
  override door (`with_overrides` judging the placement's whole table), naming the placement.

**Unit A1, the CUDA PIC family's derived lists** (`4aee3ce`).
- U37-10: one route source, `_cuda_interaction_routes` (gaussian_pic.jl), derived from `_cuda_route`
  over `_cuda_route_selectors`: 15 routes (PIC 8, Gaussian-PIC 3, soft-Gaussian 2, spectral 2). The
  PIC, Gaussian-PIC and soft-Gaussian CUDA collides branch on it, and so do two more hand copies of
  the flag chain, `_require_cuda_pic_options` and the report's `_pic_option_active`. Seven suite lists
  read it through stated filters (they had covered 3 to 6 of PIC's 8 routes); a tripwire holds it
  against the schema's Bool options times both schedules (red on a dropped selector and on a fifth
  solver type).
- `_active_cuda_launch` calls `_cuda_resolve_coverage_blocks` and `_cuda_blocks_resolved_by`; a parser
  scan of all `src/` (the old one read `src/track` alone) holds every policy-blocks rule to the
  resolvers (red on the unfixed tree at Policies.jl:1520).
- 18 hand-encoded deposit codes (15 in pic_cuda.jl, 3 in gaussian_pic_cuda.jl) and 8 kernel decodes
  read `_pic_deposit_code` and `_PIC_DEPOSIT_CODE_CIC`; the values (CIC 1, TSC 2) are pinned. The CUDA
  deposits are atomic (two runs of one tree differ by up to 9e-14), so the before/after comparison was
  106 of 106 (configuration, path) cases within 4x that floor; CIC against TSC differs by 5.4e-3.
- One `:pic_pair_schedule` receipt, `_pic_pair_schedule_receipt`: ten keys at all eight sites of both
  backends (were 9, 10 or 5); CUDA records `pair_workers = 1, inner_workers = 0, exchange = :none,
  schedule = :none`.
- `_cuda_pic_async_luminosity_enabled` removed by measurement (500k macroparticles per beam, 15 slices,
  six interleaved pairs, RTX 4500 Ada, load average 7 to 14): luminosity equal at the run-to-run floor
  (relative 4e-16 to 1.4e-15) on all three routes; per-turn medians on against off +1.4 %
  (Gaussian-PIC indexed wavefront, 0.4024 against 0.4081 s), -12.4 % (Gaussian-PIC gathered, 0.8108
  against 0.7215 s), -2.6 % (PIC wavefront FFT, 0.8082 against 0.7876 s), under the 5 % bar set before
  the measurement. A tripwire flags any constant `Bool` switch of the strong-strong files, one named
  exception (section 3, R2-3).

**Unit A2, the strong-strong options and copies** (`92e53a4`).
- The spectral luminosity mesh: six hand copies (two per file), not three, call
  `_spectral_luminosity_mesh`; a parser tripwire finds the arithmetic only in it and in
  `_pic_luminosity_mesh` (red on a re-injected copy). CPU and one-rank multi-process results bitwise
  unchanged (54 rows); the CUDA routes' 180 mesh calls compared with the old copy on their inputs, none
  differs.
- `_pic_interaction_grids`, the sizing every PIC-family route calls, refuses by name a finite extent
  whose Green table its type cannot represent (Float32 at +-1.5e20 m: before, PIC and Gaussian-PIC
  built an all-NaN table silently, and CUDA failed one pair later blaming the beam's particles); the
  slice-aligned joint verdict judges both directions, so every rank agrees. Red 19 of 28 on the unfixed
  definitions.
- `StrongStrongTask(...; loss_report = true)`: the field, keyword, schema entry, report entry and
  `:strong_strong_output` receipt field; both beams reconciled once per `execute!`, aperture or not;
  one named refusal of a non-`Bool` for both task kinds (`_validated_loss_report`; Julia 1.12's typed
  keyword names nothing). **What now prints by default**: an aperture-free run that loses particles
  under `allow_lost_particles` warns that particles were lost with no aperture responsible and prints
  the beam's loss summary (before: nothing). Cost: 147.5 us per beam per `execute!` at 1e5 particles on
  the CPU, nothing per turn.
- `gaussian_strong_beam.slice_method` and `thin_strong_beam.virtual_drift` declare their
  `alternatives`; the undeclared-enum pin's list is empty.
- The dead `_moment_denominator` pair is removed.
- `validation/gaussian_slicing_convergence.jl` re-run twice (identical tables, about 1 min each):
  |chromatic - exact| 2.68e-8 (electron on proton, was 2.76e-8) and 1.26e-9 (proton on electron, was
  1.41e-9), everything else reproduced; `docs/theory/gaussian_longitudinal_slicing.md` and the
  `GaussianStrongBeamSpec` docstring (`bc033ee`) carry the new values. The review reproduced them
  (R2).

## 2. Integration

The six worktrees were committed one by one and cherry-picked onto `main`. Two merges needed hands:

- **B1 and B2 both refused a cavity's `beta0`.** B1 gave the PTC kinds four guards of their own (the
  flexible form, the assignment guard, the snapshot's element table and member override) and a compile
  check; B2 built one table every route reads and removed the thin cavities' separate guards. The
  cherry-pick kept both sides (five files), then `b89cbb6` folded the PTC `beta0` into the table: rows
  carry the stamp of the batch that removed the spelling (`_REMOVED_IN_API_CLEANUP` or
  `_REMOVED_IN_HYGIENE_BATCH`), the PTC kinds register their rows with the value-specific remedy, B1's
  guards went, and the friendly constructors declare `beta0` so the tripwire's reflection sees the
  removed keyword. Red: the tripwire on the pre-fold source (rows without a stamp) and on the merged
  tree with the `:rf_cavity` row dropped by a prelude; green 123/123, the PTC testset 80/80.
- **A1's new allocation pin and D's one reader.** A1 read the least of three `@allocated` by hand; D's
  tripwire would have been red on the merged tree. `5f9bc4e` routes it through `least_allocated`.

After the merges: the 17 testsets the units added and A1's five, extracted on the merged tree (the
GPU for A1's), all green; the registry snapshot regenerated unchanged; a keep-going diagnostic of the
whole suite in its parallel form, CUDA active, on `bc033ee`: every worker `ok`, 710 testset units
each exactly once, 23.0 min (`result/gates/plan4/diag1_keepgoing.log`).

## 3. The neighbour review

Two independent reviewers at xhigh, read-only, from the code (`result/plan4_2026_12_06/R1`, `R2`):
R1 (elements, lattice, knowledge, analysis; 1 defect, 2 gaps, 1 doc, 6 nits), R2 (strong-strong,
tasks, test infrastructure; 5 gaps, 1 doc, 2 nits). Both confirmed the questions they were asked: every
route a removed stored key can take reaches the one table (R1, seven rows, `@elements` and knob
rebuilds probed beyond the tripwire); every committed machine file reads; the `loss_report` option's
consumer, schema, refusal, receipt and MPI fold are right; the deposit codes sit in host launch
functions; no production-like extent (3888 probed, Float32 and Float64) is refused; the parent watch
cannot kill a healthy worker (spawned from the root task on thread 1, which never exits); no converted
allocation pin lost its defect; the registry helper's container list equals what a registration
writes.

Fixed in the commit that carries this record, each red on the reviewed tree (`bc033ee` with the new tests) and green after (logs `result/plan4_2026_12_06/I/fix1_*.log`, `fix2_*.log`):
- **R1-1 (defect)**: a `Symbol`-typed knob for `misalign_convention` (docs/knob_control.md) was refused
  at every door, though the compile judges the resolved value; the doors let a knob expression through
  now (red 1 error, green 111/111).
- **R1-10**: the PTC runtime constructors, called directly on a dictionary mutated past every door,
  ignored a stored `beta0` after the fold, while the thin twin kept a table-free copy; both read the
  table now (red 2 failures, green 82/82).
- **R2-1**: Gaussian-PIC's slice-aligned owner widens the source extent by its margin box after the
  joint verdict, so a table unrepresentable only with the margin threw on that owner alone (its peers
  waiting at P > 1); judged there without a throw now, the pair flagged bad in the message every member
  reads, the reason in the agreed throw's notes. The fixture sits at half the representability boundary
  of an x extent (4.36e18 m in Float32), found through the predicate itself (red: the owner threw, 1 error; green 34/34 with the CUDA section).
- **R2-2**: the spectral CUDA collide branched on `longitudinal_kick` itself; it reads `_cuda_route`.
- **R2-4**: `count_live` on a device beam copied the six coordinate arrays to the host (48 bytes per
  Float64 particle), and the default `loss_report` now calls it once per beam per `execute!`; it is a
  device reduction now, one integer back (a CUDA testset holds the count and the host allocation: red 1 failure, the host copy; green 3/3).
- **R2-3**: `_cuda_pic_wavefront_green_fft_enabled`, the last constant switch, is declared at its
  definition and carried by a ledger row (section 7).
- **R1-8, R2-5, R2-8, R1-2 (docs)**: the four prose lists of the removed stored keys name the PTC
  `beta0`; `docs/public_api.md` says a machine the MAD-X translator wrote before 2026-12-06 stores it
  (re-export), and what `loss_report` does with an artifact on an aperture-free line; a stale comment
  at the strong-strong success path; the route source's docstring says what a route is; the stray-key
  message names the assignment order that works.

Carried to `docs/todo.md` (section 7): R1-3 (the class form with `reference` over a template storing
`gamma0`, already so for the thin cavities), R1-4/R1-5/R1-6 (the override guard family: one guard list
for every route, the reader's location on B1's refusals, the stray-key rule at the `LineEntry` door),
R1-7 (the real-class window's margin on CI, section 6), R1-9 (the census's block selection by text),
R2-6 (the exempt recorder pin), and A1's and A2's leads.

## 4. Amendments to frozen design notes

Recorded here rather than edited into their bodies (add, never rewrite):

- `design/twiss_dispersion_analysis.md`, step 9: the normalized residual is at most 3 by the triangle
  inequality, and the zero graph's is `||M_rl||_F / max(1, ||M_rl||_F)` (1 when `||M_rl||_F >= 1`), so a
  tolerance at or above 1 admits the zero graph and one at or above 3 every graph: a converged graph
  whose tolerance reaches 1 is refused as `:singular_coefficient` with the graph reported
  (`_INVARIANCE_RESIDUAL_CAP`; 3 from stage 9, 2026-09-16; 1 by owner decision 14, plan step 4).
- `design/strong_beam_element.md`, S3 and S7: the stored `mean` and `hvoffset` are no keys of the
  Gaussian strong beam; their stored forms are refused on every route by the owner's ruling of
  2026-12-05 (`_REMOVED_STORED_KEYS`), and `offset_slices!` no longer folds a stored `hvoffset`.
- `design/testing_lanes.md`, section 6.1: a worker's parent watch before its package loads
  (`pw_worker_parent_watch`); one allocation reader (`least_allocated`) and its tripwire; the
  comparator's cut-row rule.

## 5. The gate

Read from the logs (`result/gates/plan4/`), each started with its commit, tree and porcelain count:

- **The keep-going diagnostic, `diag1_keepgoing.log`** (a diagnostic, never a gate), on `bc033ee`
  (tree `0ceb385`, porcelain 0), the parallel form at eight workers, CUDA active: every worker `ok`,
  710 testset units each exactly once, 23.0 min, exit 0.
- **G1, `gate_G1.log`**, the full gate on `92e8628` (tree `5339063`, porcelain 0), the review's fixes and
  this record: **red**. 27 of 28 workers `ok`; `beam_core.jl` failed one assertion: the phase-space
  reset testset proves its host-copy spy active by expecting `count_dead(device)` to hit it, and the
  review's fix R2-4 in that commit had made `count_live` reduce on the device, so the control no
  longer reached the spy (`Expected: ErrorException / No exception thrown`, beam_core.jl:1811). The
  twelve exactly-once violations were that file's units after the failure. 21.4 min, exit 1. The
  grep of `test/` for `count_dead` that "A cost pin is a neighbour of every path it measures" asks for
  was not run before the gate; the lesson has a dated addendum.
- **The fix, `6881fdd`**: the control reads `beam_statistics(device)`, which still copies, and
  `count_dead` is pinned free of the copy beside it. `only=beam_core` with CUDA active green (40 units,
  the testset 256/256; `only_beam_core.log`).
- **G2, `gate_G2.log`**, the full gate on `6881fdd` (tree `efdaf36`, porcelain 0), the parallel form at
  eight workers, CUDA active (`cuda.jl` 591 passes, `cuda_validation.jl` 249): **green**. Every one of
  the 28 workers `ok`, 711 testset units each exactly once, 169,304 passes, 0 failed, 0 errored,
  1 broken mark (`lattice_machine.jl`, as before), 21.3 min, exit 0, "Testing Octopus tests passed".
  Compared with the diagnostic by `test/compare_gate_logs.jl`: the rows differ only in the five
  testsets the review's fixes changed or added (the extent refusal 30 -> 34, the convention 106 ->
  111, the phase-space reset 255 -> 256, the PTC cavities 80 -> 82, the device `count_live` new
  with 3).
- The every-run real-class window line of G2: accepted extreme 0.0984 of the floor at multiplier 3
  (0.295 at 1, so the window [2.95, 3.36], margins 1.017 and 1.12), rejected extreme 11.2.

The commit that carries this section is markdown only; the fast lane runs on its tree before the
push (`fastlane_final.log`), and the push carries the gate's tree unchanged in code.

## 6. Questions for the owner (the next handoff asks them)

1. **The real-class window on CI.** At 3 the native accepted-side margin is 1.6 % (2.95 against 3);
   the quantity is the rounding split of a Jordan pair and moves with the BLAS and CPU arm (2.67 on
   the Haswell arm). CI's runners are an arm no local configuration reproduces, and their logs need
   admin rights to read. A CI run red on that assertion is the window moving off the constant there,
   a finding, not a pin to widen. The CI run of this batch's push is the first measurement there.
2. **The zero graph below the cap.** Cap 1 does not refuse the zero graph on a map with ||M_rl||_F < 1
   (its residual is ||M_rl||_F, admitted by a floor in (||M_rl||_F, 1)). Close that too, or leave
   decision 14 at the band [1, 3)? And `_dispersion_to_graph`, a second, uncalled copy of (D7) that
   refuses only an exact zero: remove, or floor it?
3. **`Beam`'s keywords**: schema the Gaussian and RNG keywords (`emit`, `beta`, `alpha`, `cutoff`,
   `rng_id`, `rng`) as a class in `beam_initialization_option_schema`, or keep them on `Beam`?
4. **The PTC cavities' `gamma0`** is now required (the old default `beta0 = 1` has no finite
   equivalent): keep it required, or take it from the executing beam's reference when omitted?
5. **The patch's own `convention`**: bring it under the construction-time one-table rule
   `misalign_convention` follows now?
6. **Removed keywords given as `nothing`** (`LumpedRadSpec(; sigma = nothing)`,
   `GaussianStrongBeamSpec(; mean = nothing)`): refuse presence, as the cavities' `beta0` is, or keep
   `nothing` as "not given"?
7. **The in-place stray-key order**: on a voltage-built cavity `entry.mc2 = P` before `entry.e0 = E` is
   refused (the message says so); acceptable, or defer that clause to the compile?
8. **The strong-strong `loss_report` default** prints and warns for previously silent aperture-free
   runs that lose particles: keep `true`, the `TrackingTask`'s rule?
9. **A1's leads**: the Gaussian-PIC `:cuda_pic_algorithm` receipt echoes three refused-unless-default
   flags (keep or drop the fields?); measure and remove `_cuda_pic_wavefront_green_fft_enabled` as the
   async switch was?; CUDA's `inner_workers = 0` in the pair-schedule receipt (or a `device = true` key)?
10. **D's**: the exempt recorder pin (restructure so each reading takes a fresh recorder?); the parent
    watch kept only during the load?

## 7. Ledger

Closed into the archive (`todo_ledger_archive.md`, "Rows retired by plan step 4, the hygiene batch"):
the stored forms of the removed spellings; `Beam`'s explicit `rng`; the PTC finite-length cavities;
the stray cavity key; the hygiene batch; the parallel gate's stage 2 follow-ups. The Twiss row closed
in part (item (3), the benchmark-maps header, stays for benchmark C's next regeneration); F-179 left
the Minor-findings pointer row (eleven ids remain); the Phase 13 row notes the two items carried
stale. Opened: "Plan step 4's questions for the owner" (section 6) and "Plan step 4's leftovers:
review and unit leads" (section 3's carried leads, A1's five leads and A2's seven candidates). CI run
513 (`c3b1034`, 39 min 19 s, green) recorded in the archive's table.

## 8. Lessons recorded

In `../experiences.md`: "A carried audit item is re-measured on today's tree before it is worked"
(two items found fixed, three counts drifted upward); "A shared rule decided before a fan-out still
needs its mechanism decided" (B1's guards beside B2's table); "A bitwise before/after on a CUDA
route needs the same tree run twice first"; "A task's timer does not fire while the main task does
not yield"; "A census over the fixture lists missed the one case the decision moved"; "A verdict
taken before a widening is not a verdict on what is built" (R2-1); "A typed keyword is not a named
refusal".

## 9. Not verified

- Any route at more than one MPI rank beyond what the gate's `mpi.jl` runs: the R2-1 fix (the
  margined owner's flag) is shown on the owner directly at one rank, not under a launcher with peers
  waiting; the `loss_report` fold's collective was read, not run at P > 1 by a unit.
- The real-class window on CI's runners (section 6, question 1) and on any arm but the native and the
  Haswell one.
- The async luminosity measurement is relative (one GPU model, a shared node at load 7 to 14).
- The CUDA `count_live` cost on a production-size beam: shown free of the host copy by its allocation
  pin at 1e5 particles, not timed.
- The parent watch off Linux (it reports that it was not asked) and on CI's shard jobs beyond the
  driver's self-test.
