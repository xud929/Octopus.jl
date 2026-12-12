# The rounding policy's simplification batch: its second session (2026-12-11 and 12)

The second of the batch's sessions ([`../design/rounding_simplification.md`](../design/rounding_simplification.md), its
section 11), under the handoff the owner approved on 2026-12-11 ([`../HANDOFF.md`](../HANDOFF.md) as it stood at
`d1c5e0b`, section 8): unit U1 (the reader of section 1, the declared classes, the instance set, the removal of section
4.3, the two suite files, the docs), split by the coordinator into U1a, U1b and U1c; unit U3 (one Float64-accurate w(z)
on both backends); unit U5 (the Forest-Ruth coefficients consistent in T, the owner's answer 1, and the misaligned
identity short-circuited, answer 4); unit U7 (the large-step warning at order 2, answer 2); and the review's first pass
(reviewer RV). Evidence: [`simplification_batch_s2_2026_12_11_evidence/`](simplification_batch_s2_2026_12_11_evidence/)
(each unit's probes and outputs, the units' reports as their final messages gave them, the coordinator's briefs and
checks, the reviewer's leads).

## 1. The interview and CI run 526

The state of the handoff's section 1 verified with no difference: `main` level with `origin/main` at `448dc3a` after a
fetch, the tree clean, the worktrees the main checkout and `paper-cpc`, no job of the session's, the GPU idle. CI run 526
(id 48874975554, `448dc3a`) read green before the questions: six shards and the join in 52 min 30 s;
`elements_tracking.jl` 22.5 min against run 525's 20.8 (unit U2's tripwire, about 4.5 min locally, added 1.7 on the
runner), `mpi.jl` 48.9, `lattice_machine.jl` 24.4 and `examples_validation.jl` 16.9 (runner variance both ways). The
owner's answers, one interview of four questions, every recommendation taken: (1) the Forest-Ruth coefficients fixed in
the kernel (U5); (2) the warning widened to order 2 with C3o, measured first (U7); (3) each of the census's B regimes
beyond the note's list a `DeclaredClass` with its own row; (4) a misalignment on an element with no field and no length
short-circuited at compile; (5) the survival threshold 0.25 with its two exemptions, the strong long magnets at 2 passes;
(6) the scope and setup as recommended; (7) the push on a green gate without asking again, the units' worktrees retired
once integrated; (8) the Perlmutter harness not yet run, carried. Committed as `d1c5e0b` with CI run 526; the answers on
their rows `29ae11e` (the census's row split into three, one per regime); the skew-content row `7931719` (a declaration
with no open row to name).

## 2. The work

Seven subagents (Claude Opus 5.5), each in an agent worktree and a depot of its own
(`result/simplification_batch_s2_2026_12_11/bin/jl-*`): U1a (xhigh, NUMA node 0), U3 (high, node 0, the GPU), U5 (high,
node 1), U7 (high, node 1) in parallel; then U1b (xhigh, node 0) and U1c (high, node 1) in parallel on U1a's tree; the
reviewer RV (xhigh, node 1) beside U1b. The GPU was shared (U3 timed on it with the co-tenants named). Briefs in the
evidence's `coordinator/`, reports in its `reports/`. Each unit committed on its branch; the coordinator fast-forwarded
or cherry-picked onto `main`, wrote the ledger and retired each worktree.

### 2.1 Unit U7: the warning at order 2 (`f6465de`; high)

`_warn_dk_large_step` judges orders 2 and 4 with C3o unchanged; the memo's key (the Float64 magnet, whose type carries
the order) keeps the two apart. Measured first on the base: silent losses FX1a 1 of 49, FX1b 4 of 54, the new
independent grids IG2a 1 of 95 and IG2b 22 of 60 (every IG2b miss a rectangular bend lost after the window), false
alarms 0 on every grid; the row's eight losses at or below 0.25 rad per step: seven warned, the eighth C3o's documented
miss. No pin moved; the ESR, HSR, fingerprint and triage print no warning. Cost: a fresh compile 189 to 225 us against 92
to 132, a warned compile with its remedy search 3.0 to 3.4 ms. Two findings opened rows: the ring-level optics a
single-magnet check cannot see (three silent ring losses, three false alarms at order 2, 1000 turns), and the `:exact`
twin keeping the probe on orbits 0.1 to 1 m off axis under the 1 m loss rule.

### 2.2 Unit U1a: the reader, the declarations, the instance set (`bbb96ca` .. `09f3297`; xhigh)

Built beside the per-kind classes: the constants (32, 64, 16, 1024, 8) and `DeclaredClass` in `src/track/Track.jl`; the
element-boundary scale recorded by a hook in the CPU route's elementwise plan, for the 256-bit arm only (bitwise the
same at 1 and 4 workers); the reader `src/contracts/rounding_reader.jl` (one entry `_rounding_read`: determinism, G with
lazy envT, X with C_A(P) and lazy envX, category C, the untouched check, a declared instance by its two bounds at every
turn up to its turns, a line with a declared member, the named cases; the triage's `distance`, `perturbed` and three
verifications moved in); twelve declarations beside their kernels (bounds the census's worst x 4 to a power of 2,
re-read on the unit's tree), `_lattice_survives` at 0.25; `_rounding_instances(T)`, 274 rows per precision, turns judged
at every turn up to the row's; the two suite files `rounding_float64.jl` and `rounding_float32.jl` (18.9 / 16.9 min).
Red witnesses: a synthetic G pair, a CUDA arm moving an untouched coordinate by one ulp, R1-1 and case L at 16 cells red in
the turn-end scale and A in the element-boundary scale, a stale declaration, a closed todo row, an unverified reference.

### 2.3 Unit U5: the misaligned identity and the Forest-Ruth coefficients (`98fb46f`, `86fe7de`, `2dc6118`; high)

A misalignment on an op declaring `_tracks_as_identity` (the marker) with L = 0 and h = 0 compiles to the op itself:
bitwise on CPU and CUDA (the base moved x on 1867 of 2000 particles at a 1 cm offset), apertures, observers, the survey,
`one_turn_matrix`, knobs and the TOML round trip unchanged in meaning; girders and zero-strength kinds keep the wrap.
`_forest_ruth_coefficients(T)` forms d2 = 1/2 - d1 and k2 = 1 - 2 k1 exactly in every T; Float32 case L's need k at
20 turns 24.9 / 31 -> 4.59 / 5.87 (32 cells, nst 1 / 4); Float64 not bitwise unchanged (`_FR_D2` one ulp from 0.5 -
`_FR_D1`); 88 of 360 fingerprint arrays re-recorded; the drift-kick design walks the consistent set in 256 bits, not the
element's rounded set (3 to 5 times worse on the Float32 pins: the design is O(angle) where the beam is O(1e-4)).

### 2.4 Unit U3: one w(z) on both backends (`2e63c0a`, `faa1774`; high)

`faddeeva_w_upper_reim`, Weideman's rational form at N = 40 (coefficients computed in 512 bits) with `fma` Horner steps
and Johnson's continued fraction re-zoned, the one function the host and the device kick call: at most 4.1 eps of the
256-bit w on M's grid (the host's `erfcx` 62.6, the device's N = 32 form 1393). Every strong-beam instance from eta 0.2
up within X and G with no class (the two-beam `cuda.jl` line's CUDA arm 17.2 -> 0.205 times the bound); the device's
Float64 algorithm declaration removed at the coordinator's request; the near-round rows' worst 9.44 -> 1.73 (still
declared). Float32 evaluated in Float64: within X everywhere, at the price of a Float32 GPU turn with a strong beam 4.3
times slower on this host's GPU (an owner question). Moved: the host-device algorithm test (now 0 ulps), U2's 256-bit pin
(one ulp), `strong_strong.jl`'s F-29 (two GPU kernel shapes, 1.96e-16 apart, the file's 1e-14),
`near_round_gaussian_transition.jl`'s calibration floor 0.4 -> 0.25.

### 2.5 Unit U1c: the triage and the fingerprint on the reader, the docs (`2a745fa` .. `dfb2186`; high)

The triage reads Octopus's constants, the reader's metric, members and reference step, and the instance set; a reader
column per row. Its full run on the reader (16 threads, N = 2000): every 256-bit reference verified; Float64 A 216, B 30,
F 28, Float32 A 217, B 30, F 27, every B and F row a declared instance. The fingerprint: CPU arrays bitwise between trees,
CUDA by G per tree (182 within), `whole_line` by X (within). The documents of the note's section 9.

### 2.6 Unit U1b: the removal and the contract's G (`f431b28` .. `cb2c049`; xhigh)

The per-kind classes and their machinery removed (the note's section 4.3) behind a removal tripwire in `core.jl` (every
symbol, the `_ROUNDING_EDGE_` and `rounding_class_` prefixes, comments included); the element contract judges G on its
own runs, keys `:rounding_judged`, `:rounding_turns`, `:rounding_summary`, `:rounding_note`, `:rounding_violations` /
`:rounding_diagnostic`, no alias; the regime table's kept rows literals in `_rounding_instances`; the instance set's label
filter; the readers re-pointed (`elements_tracking.jl`, `cuda.jl`, `emittance_interface.jl`, `turn_modulation.jl`,
`contracts_metadata.jl`, the backend script and `lattice_cells.jl`); U2's route and widening testsets moved into the
rounding files. `elements_tracking.jl` 22.0 min (34 before); the backend script 844 s, 272 + 272 instances within G, the
composed line judged with no twin.

### 2.7 Coordinator

The approval, CI run 526 and the ledger; the briefs (U1 split in three); each unit's integration (one conflict resolved by
hand: U7's and U5's new testsets at one place in `elements_tracking.jl`, both kept and U7's `end` restored); messages
to running units as others landed (U3 asked to rebase and drop the device declaration; U1b told of U5's four expected
reds and of U3); a README sentence of U1c's made true (`4af680e`); the declarations' stale `>= 12` (U3's removal, found by
U1b) and the triage's quick mode built through `labels=` (`f57d577`: 137.5 s against 341.8); U3's stale wait loops
stopped; the record, the lessons, the handoff, the gate.

## 3. The review's first pass

Reviewer RV (xhigh, node 1) on the integrated tree, read-only but for its evidence ([leads](simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md),
[report](simplification_batch_s2_2026_12_11_evidence/reports/RV_report.md)): UF, U6, U2 and U1 with the neighbour audit
of the routes and the warning, as approved, U7's warning included and U1b reviewed when it landed; U3 and U5 read where
they touch it (their own pass is the next session's). 3 Major, 7 Minor, 7 Note. **RV-1** (Major, fixed in the session by
`f57d577`): the declarations' hand count `>= 12` went red when U3 removed the twelfth declaration, and the file stopping
at its first failing unit hid three later testsets, which U3 had reported green; the same early stop hid 81 of 156
`elements_tracking.jl` units from U5's integration to U1b's (82 of 83 pass extracted). **RV-2** (Major): the 256-bit
reference's verification cannot see a data path narrowed in code (a reference whose BigFloat w(z) goes through the arm's
Float64 function verifies, and X reads a 53,600-ulp defect as 6.78 ulps); a per-coordinate nudge at two sizes separates
genuine from narrowed references in the reviewer's trial. **RV-3** (Major): the near-round declaration's exact bound 8192
is 8 times the rule on the integrated tree (worst 145.6 ulps -> 1024), its witness at 1.03; the skew body's Float32 bound
2 times the rule after U5. The Minor and Note leads (RV-4 to RV-17) are one row. Sound, re-verified: U1b's contract G,
the warning on every compile route and its memo under concurrency, UF's faces, the widening on every spec instance, the
reader's thread-count invariance, the CUDA arm on the device for every row, every declared instance within its bounds at
N = 2000 on both arms, the witnesses beyond C_A(P) max(envX, 1). The fixes are the third session's.

## 4. Decisions the coordinator took (engineering defaults, recorded)

- Unit U1 split into U1a (build beside the old machinery), then U1b (remove) and U1c (triage, fingerprint, docs) in
  parallel with no file in common, the contract's six keys fixed in both briefs: each half fits one agent's context.
- U5 carried both of the owner's element answers (1 and 4); U7 a unit of its own; the census's three regimes and the
  skew-content declaration given rows before U1a started, so that its tripwire read open rows.
- U3 asked, mid-unit, to rebase onto U1a and remove the device declaration itself (the unit that removes a cause removes
  its declaration).
- U3's Float32-in-Float64 evaluation landed (accuracy within X first, the 4.3x Float32 GPU cost an owner question), and
  its F-29 re-point accepted (the policy makes no CUDA bitwise claim across kernel shapes).
- U5's optional patch to the old regime table not applied (U1b removed the table).
- The review's scope widened to U7's warning (the approved "neighbour audit of the warning") and to U1b, which landed
  during the pass; U3 and U5 context only (the second pass).

## 5. Measurements

Each unit's report carries its tables with probes and outputs. Timings on a shared machine (up to seven Julia processes,
the GPU shared): U7's compile costs pinned to one core with the load stated; U3's device costs with the co-tenants'
utilization sampled; the suite minutes from runs with neighbours. The coordinator's checks on `main` (`f57d577` and
after): the triage's quick mode 137.5 s against U1c's 341.8 (A 10, every reference verified, the reader green 10), its
rows built alone in 28.6 s; the two rounding files whole on `532849c` (`only=`, node 0, CUDA active, the GPU shared):
`rounding_float64.jl` ok, 8 units, 1775 passes, 18.9 min; `rounding_float32.jl` ok, 5 units, 1725 passes, 16.9 min;
every unit exactly once (`coordinator/only_rounding_float*_532849c.excerpt.out`). The reviewer's reruns on the same
`src/` read 19.0 and 17.1 min. `elements_tracking.jl` 22.0 min in U1b's final run (34 before the class testset's
removal); `test/suite_minutes.tsv` not rewritten (a small observation).

## 6. The gate

The session touches `src/` (the reader and its element-boundary hook in the CPU route, a concurrency surface; the
declarations; the removal of the per-kind classes; the contract; the misaligned identity; the Forest-Ruth coefficients
in every order-4 kernel; the Faddeeva function both backends evaluate, CUDA-reachable; the warning), tests (two new suite
files, the removal tripwire, a layout change), validation scripts and documentation: the matrix's rows for element
kernels, contracts and acceptance, symbol removal, CUDA-reachable code, concurrency surfaces and test infrastructure; the
full gate, CUDA active. It ran in its parallel form, CUDA active on a GPU free of the session's other jobs, in the
coordinator's depot (`result/simplification_batch_s2_2026_12_11/bin/jl-CO`), from a detached worktree of the commit
carrying this record, the session's final tree, preceded by `only=core` on the same tree; logs
`result/simplification_batch_s2_2026_12_11/gates/only_core_<that commit>.log` and `full_gate_<that commit>.log`. The
push followed only a green gate; a red one would have stopped it and been recorded in the next handoff. The AVX2 arm:
the push's CI run stands in for it.

## 7. Questions for the owner (the next handoff asks them)

1. The Float32 strong beam on the GPU (row "The Float32 strong beam on the GPU evaluates w(z) in Float64: a Float32 turn
   4.3 times slower"): keep the Float64 evaluation, evaluate Float32 in Float32 with a Float32 declaration near eta 0.05
   to 0.1, or a Float32-accurate algorithm in Float32 arithmetic.
2. The two wide declared bounds (lead RV-3): re-derive both by the rule (the near-round 8192 -> 1024, the skew body's
   Float32 2048 -> 1024), and keep a B at 1.03 to 1.75 of the bound declared.
3. A ring-level check of the drift-kick step (U7's row "A single-magnet survival check cannot see the drift-kick step
   moving a ring's optics"): a ring-level comparison (tunes or survival against the `:exact` ring), or document the
   limit.
4. The warning's loss rule (U7's row "The large-step warning's `:exact` twin keeps the probe on orbits far off axis"): a
   chamber-like amplitude for both models, or document.
5. The third session's scope: the review's fixes (RV-2, RV-3 and the Minor and Note leads), the second review pass over
   U3 and U5 and the fixes, the gate and the push.
6. Carried: the Perlmutter harness.

## 8. Ledger

Closed into the archive (section "Rows closed by the simplification batch's second session"): "The order-2 drift-kick
body's silent losses: the large-step warning's scope" (U7) and "The Float32 order-4 integrator's Forest-Ruth coefficients
are rounded in the kernel, not in the 256-bit reference" (U5); split by the owner's answer 3 (section "A row split by the
owner's answers at the simplification batch's second session"): "The census's B regimes beyond the note's list" into
three rows (a body of many steps, a misaligned curved element, the patch with offsets and angles). Opened: those three;
"The drift-kick body with skew content reads beyond the exact bound" (a declaration's row); "A single-magnet survival
check cannot see the drift-kick step moving a ring's optics" and "The large-step warning's `:exact` twin keeps the probe
on orbits far off axis" (U7); "The Float32 strong beam on the GPU evaluates w(z) in Float64: a Float32 turn 4.3 times
slower" (U3, an owner question); "The 256-bit reference's verification cannot see a data path narrowed in code",
"Two declared bounds are wider than the census's rule on the integrated tree" and "The simplification batch's first
review pass: its Minor and Note leads" (RV); "Small observations of the simplification batch's second session" (fifteen
items). Marked: the plan of record and the simplification row (the second session done), the near-round strong beam
row (U3's numbers; the declaration stays), "Small observations of the simplification batch's first session" (item (3)
done by U5; item (5) decided). At the approval: CI run 526 in the archive's CI table. The open table: 60 rows at the
session's start, 68 at its end (three closed, eleven opened). Index: this record and the evidence directory in
`../README.md`. Lessons: in `../experiences.md`, from "A file that stops at its first failing unit hides every unit after
it" on.

## 9. Not verified

- The review's second pass (U3, U5, the third session's fixes) not run; the reviewer did not cover the validation
  scripts, `cuda_validation.jl`, the suite files other than the rounding files and `elements_tracking.jl`, U6's and U7's
  grids and rings, U2's 256-bit w(z) accuracy, device IR or GPU timings.
- Every timing on a shared machine (up to five units, the GPU shared); U3's device costs with idle co-tenants' contexts
  on the GPU (utilization sampled); no data-centre GPU measured for the Float32-in-Float64 w(z).
- `validation/strong_beam_kick_fingerprint.jl` (a two-tree guard whose elliptic lines move with U3's w(z)) not run.
- The merged tree as a whole first run by the gate (each unit ran its own files on its own tree; the coordinator ran the
  two rounding files and the triage's quick mode on `main`).
- `test/suite_minutes.tsv` stale; CI's shards are split by it (no verdict reads it).
- The near-round declaration's and the skew body's bounds stand as U1a wrote them until the third session (RV-3).
- The Perlmutter harness (carried).
