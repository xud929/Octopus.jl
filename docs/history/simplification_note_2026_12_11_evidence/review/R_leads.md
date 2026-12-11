# Reviewer R: leads on `docs/design/rounding_simplification.md` (2026-12-11, tree 634d7d3, read-only)

Format of `docs/comprehensive_audit.md`: each lead with its id, severity, the note's line and the code anchor, the
claim, the reproduction and its output, the suggested direction (never a patch). Probes in
`/tmp/claude-octopus-sn/R/probes/`, outputs in `/tmp/claude-octopus-sn/R/out/` (first line of each output: the command,
the pinning, the tree). Every Julia run through `result/simplification_note_2026_12_11/bin/jl-R`,
`--project=/cfs/ad/dxu/Library/Julia/Octopus` (one exception, the PSD seam's ForwardDiff check under "Sound", in a scratch environment
`/tmp/claude-octopus-sn/R/fdenv` holding ForwardDiff 1.5.0, since ForwardDiff is only a test/weak dependency). M's seams
(`M/m_common.jl`) and M's measurement function (`M/m1_measure.jl`'s `measure_m`, extracted verbatim) were reused
unchanged, so my numbers are the triage's metric unless a lead says "steady scale" (the note's section 1 metric,
computed with every turn snapshotted).

## Major

### R-1 (Major): the lens row R1-1 is no witness of X under the note's own metric; the steady scale reads it 3.6 ulps

- Note: section 2, lines 143-145 ("the two `:not_measured` lens rows ... become the exact check's red witnesses ... the
  testset asserts that X names them B"), section 4.1 line 232 (the lens row in the declared-items table), U1's red-first
  test "X's lens witnesses" (line 623); against section 1's metric, lines 83-92 (the causal steady scale).
- Code: the rows at `src/contracts/Contracts.jl:2491-2498`; the policy's own reading, `docs/design/rounding_policy.md:143-144`
  ("a cancellation of the LINE (x imaged onto px and back), not of a formula; they stay NOT JUDGED").
- Claim: in the note's steady scale, R1-1 (thin lens k1l 100 then a 1 cm drift) is 3.3 ulps (x, t = 1) and 3.6 ulps
  (px, t = 3) from exact on both arms and both precisions, so X passes it; its 456-840 ulps are exactly the scale dip the
  steady scale was introduced to remove (x's scale at turn 1 is 3.2e-7 against an input scale of 1e-4). R1-7 stays B in
  both metrics (py 489-813). So the red-first witness the note names for U1 cannot be red for R1-1, and the policy
  itself classes both rows as line cancellations, not formula B's (the message X prints, "rewrite the formula from
  small quantities", does not apply to them).
- Reproduction: `probes/r_metric_witnesses.jl` (2000 particles, CPU and CUDA under the session's GPU lock, 256-bit
  reference and 8 envX members, every turn 1..3). Output `out/r_metric_witnesses.out`:
  `thin lens k1l 100 then a 1 cm drift (R1-1) | Float64 | CPU | t=1 | today: x 840.2 ulps, envX 1.24 ... B | steady: x 3.282 ulps (scale now 3.168e-07, steady 1.000e-04), envX 0.00486 ... pass`;
  t = 3: `today: px 456 ulps ... B | steady: px 3.563 ulps ... pass` (CUDA 454 / 3.55; Float32 434 / 3.39).
- Also measured there (sound): every other B the note keeps stays B in the steady scale: the quarter turn (x 5353 /
  4805-6393 steady), the half-turn edge, marker x_pitch and y_pitch, the sextupole and octupole at 1 cm offsets, the
  solenoid at pi per step (2 and 3 turns), damping inside dispersion maps (1.06 to 1.52 of the bound), R1-7.
- Direction: take R1-7 alone (or a formula B such as the marker pitch) as X's witness; state in the note that the steady
  scale moves R1-1 from B to A, and decide with the owner whether a line cancellation is a B at all (the policy says it
  is not).

### R-2 (Major): the Float64 near-round B extends to eta about 0.1, far past the 0.01 edge; the instance set has no row there and the note's mechanism and fix are the switch's

- Note: section 4.1 line 235 ("eta 3e-4 to beyond the 0.01 edge ... 11 instances"), section 4.2 lines 280, 289-293
  ("the near-round switch's balanced error ... which no Faddeeva algorithm removes"), 306-310 (the near-round
  declaration "with a row for the switch's balance in Float64 (its C_BE and its series' length)"), 283-284 ("Float32
  needs no class. Every algorithm fits everywhere"), U3's done-when line 625 ("every elliptic instance within G and X
  with no class").
- Code: `src/elements/strong_beam.jl:2101-2124` (`_elliptic_gaussian_kick_principal`, the Faddeeva difference
  `A * (faddeeva_w(z1) - B * faddeeva_w(z2))` at :2119), :2126-2144 (the near-round branch), :1859-1867 (the switch:
  Float64's outer edge `(8/3 x 64 eps)^(1/4)` = 4.4e-4, so every regime row from eta 5e-4 up, the 0.01 edge rows
  included, already takes the plain Faddeeva difference); `_ROUNDING_EDGE_NEAR_ROUND_ETA = 0.01` (:727) is the class's
  regime edge, not the kernel's switch.
- Claim: with M's seams and harness, the host `erfcx` arm (the accurate algorithm U3 targets) in Float64 is beyond
  C_A max(envX, 1) up to eta 0.05 and at the bound at 0.1: eta 0.005 2.26, 0.02 1.45, 0.03 1.19, 0.05 1.08, 0.07 0.92,
  0.1 0.997, 0.2 0.52, 0.3 0.505, 0.5 0.465, 0.8 (60 x 20 um) 0.21, flat 200 x 3 um 0.11 (M: 0.98 is 0.06 to 0.41).
  So the B is the Faddeeva difference's cancellation over the whole moderate-eta range, not the switch's balance (the
  switch acts below 4.4e-4 only); a rebalanced switch with a longer series would have to reach eta about 0.1 to cure
  it. The regime table has no row between 0.01 (1 + 1e-6) and the elliptic beam's 0.98, and the note's row rule ("a row
  stays where it activates a branch no other row reaches") adds none (the branch is the same), so the census (U0)
  cannot see it; after U3 (one accurate function on both backends, the elliptic class removed) a row at eta 0.02 to
  0.1 would read X red on both arms with no declaration covering it, and without a row nothing judges that range. In Float32, the host-run Weideman form is beyond
  C_A at eta 0.05 (1.13) and 0.07 (1.07), and the device arm sits at 0.905 / 0.734 of the bound with the Float32
  strong-beam bounds removed (margin 1.1), so "every algorithm fits everywhere" does not hold off M's instances.
- Reproduction: `probes/r_strong_unchosen.jl` and `probes/r_strong_eta_scan.jl` (M's `measure_m` and seams verbatim,
  2000 particles, 3 turns, CUDA under the lock, every reference verified: leaves, 2^-180 nudge, 512-bit gap). Outputs
  `out/r_strong_unchosen.out`, `out/r_strong_eta_scan.out`, e.g.
  `R near round, eta 0.05 | Float64 | cpu=88.3 py (1.08 x C_A max(envX,1)) | gpu=631 px (7.58 x ...) | cc=631 px | envT=85.6 py | envX=1.3 px`,
  `R near round, eta 0.05 | Float32 | cpu=14.1 py (0.172 ...) | gpu=74.1 py (0.905 ...) | cpuW=92.4 py (1.13 ...)`.
  G holds on all of eta 0.005 to 0.5 (CPU-CUDA / envT 2.6 to 12.7) and fails from about eta 0.8 (60 x 20 um: 799 /
  16.2 = 49; flat 200 x 3 um: 648 / 10 = 65), consistent with the elliptic algorithm class.
- Direction: measure the near-round B's extent in eta before declaring it (rows at eta 0.02, 0.05, 0.1 in the instance
  set, guarded on the kernel's eta), name the mechanism as the Faddeeva difference's cancellation at moderate eta, and
  make the cure's row say how far the series must reach; re-word the Float32 statement to the arms actually run and
  their margin.

### R-3 (Major): a line holding a declared member is judged by G, but G fails on two of the elliptic class's own seven instances (the cuda.jl lines)

- Note: section 1, item 5, lines 79-80 ("a line holding a member of a declared class (X not judged ...; G still
  judged)"); section 4.1 line 236 and 4.2 line 279 (the elliptic algorithm class's 7 instances include "the two
  `cuda.jl` lines"); section 5 line 380; the contract's row line 106 (G on the caller's line).
- Code: the rows `src/contracts/Contracts.jl:2486-2489` (`_cross_backend_strong_beam_line(:elliptic_between_drifts)`,
  `(:two_beams)`), the per-op hook `_declared_class(op)` the note proposes (line 260).
- Claim: `_declared_class` is per op and the line rule goes, so nothing gives a line its member's CPU-CUDA bound; G on
  the two lines reads 630 / 17.5 = 36 x envT and 1332 / 17.7 = 75 x envT in Float64 (M's own table), red at U1, and the
  contract on any user line with an elliptic Float64 strong beam reads a G violation until U3 lands. The note both
  lists these lines as members of the declared class and states the rule that judges them by G.
- Reproduction: `M/m1_table.md` rows "an elliptic strong beam between drifts, misaligned (cuda.jl sub-line) | Float64
  ... CPU-CUDA 630 py | envT 17.5 py" and "two strong beams in one misaligned line ... 1332 py | 17.7 py"; with
  32 x max(envT, 1) = 560 and 566.
- Direction: state the composition rule for G on a line with a declared member (the member's cpu_cuda_bound
  propagated to the line, or the line instance itself declared, with its tripwire), and say what the contract reports
  for a user's line holding one.

### R-4 (Major): the per-pass rule fails on a sliced case L; P counts element specs, not the roundings, and k came from one nst = 1 ring

- Note: section 1 line 58-59, section 5 lines 345-364 (k = 16 from case L, "P counts the element specs a line holds (a
  sliced element once)"), question 12; U4 (line 626).
- Code: the case L recipe `src/contracts/Contracts.jl:2871-2882` (every magnet nst = 1, order 2); the lattice cells the
  instance set also holds use nst = 4, order 4 (`Contracts.jl:2772-2789`).
- Claim: on instances M did not run: case L at 64 cells (nst 1) needs k 3.1 to 4.9 (sound, inside 16); the same
  ring with every magnet sliced nst = 8, order 4 needs k 8.5 / 10.1 (Float64 / Float32) at 8 cells and **22.5 / 26.6
  at 16 cells, 1 turn** (x 594 / 702 ulps of the steady scale, envX 2.08, C_A(P) max(envX, 1) = 422.5): red under the
  proposed rule on a well-conditioned line where every particle lives; 14.4 at 3 turns in Float32. No element is a B:
  every element of the sliced cell alone is within 8 ulps of exact on the point's beam (`out/r_caseL_sliced_diag.out`,
  part a), and each of elements 42 to 81 alone, fed the beam as it arrives there (x up to 4.3e-3), within 9.8 ulps of
  max(|in|, |out|) (`out/r_caseL_sliced_diag2.out`). One pass of the line's prefixes reads 17.7, 33.9, 48.3 ulps at 1,
  2, 4 cells, then x 453 at 6 cells, 76.6 at 8, x 133 at 10, px 480 at 12, 55.9 at 14, x 594 at 16 (part b): the jumps fall where x at the prefix's end is
  small against its values inside the line (the state after 4 cells has max |x| 3.2e-3 by dispersion), i.e. roundings
  made at the line's intermediate scale read against a small end scale (the policy's item 7 kind), which neither envX
  (a one-ulp move of the input) nor a steady scale sampled at turn ends sees, and which the number of integration
  steps, not of specs, multiplies. The integrator's order matters more than the slicing: the 16-cell line, one pass,
  reads x 79 (case L as is, nst 1 / order 2, `N/caseL_causal_scale.out`), 238 (nst 8 / order 2), **427 (nst 1 /
  order 4)**, 432 (nst 4 / order 4), 594 (nst 8 / order 4) (part c), so case L with order-4 magnets and no slicing at
  all needs k about 16 (envX not run for that variant; at the sliced variant's 2.08, 16.2). The lattice cells in the
  instance set are order 4.
- Reproduction: `probes/r_caseL_unchosen.jl` (CPU arm, 2000 particles, every turn snapshotted, the Float32 reference
  from Float32-rounded parameters as the note proposes), output `out/r_caseL_unchosen.out`:
  `B: case L sliced | Float64 | cells 16 | nst 8 | order 4 | elements 161 | t=1 | P=161 | ... worst x: d 593.5 ulps (steady), envX 2.08, need k 22.5, C_A(P)max 422.5 -> RED`.
- Direction: derive the rule on at least one sliced line (the cells are nst 4) and on a line with a large intermediate
  scale, or count P in integration steps; U4's "k re-read on the cells and lines" should name a sliced long line as a
  witness, not only the instance table's lines.

### R-5 (Major): the gate estimate omits the CUDA arm's compile of the long lines the note adds

- Note: section 10, lines 597-606 (the new worker "about 15 min ... 19 min"; "up to 9.6 of the arms' compile" from
  the kinds and the regime rows), lines 612-614 (the CUDA arm's script "gains G's envT (under 8 s) ... against its
  853.3 s and its 1800 s guard"); section 2 line 147 (case L at 8 and 32 cells added; also R2-14's twins, the faces'
  twins, the strong long magnets, the 15 registry examples and the 22 backlog rows).
- Code: `validation/tracking_backend_consistency.jl` (the per-kind arm, :397-587), the suite's rounding testset
  (section 10's new `test/suite/rounding.jl`).
- Claim: a fused CUDA kernel's first call on case L is its compile, and it is minutes per precision. Measured inside
  the GPU lock (no wait in the timer), 2000 particles, 3 turns: 8 cells 62.6 s (Float64, the process's first CUDA call)
  and 49.5 s (Float32); **32 cells 270.4 s (Float64) and 373.9 s (Float32)**, against 0.004 to 0.075 s for a second call
  (`out/r_caseL_cuda_cost.out`; unit M's lock-inclusive t_gpu, `M/m4_n2000.out`, read 190 / 406 s). Both readers the
  note names run every instance on CUDA: case L at 8 and 32 cells adds about 12.6 min to the suite's rounding worker
  (estimated at 15-19 min, so about 28-32 min: the gate's critical path, over the other workers' 27 min and the
  31.9-min wall) and about 10.7 min (32 cells) to 12.6 min to `tracking_backend_consistency.jl` (853.3 s today, so
  roughly 1500-1600 s against its 1800 s guard), before the R2-14 twins, the faces' twins, the long magnets and the
  backlog rows' own compiles. None of this is in section 10.
- Reproduction: `probes/r_caseL_cuda_cost.jl` (pinned 48-55, membind 0, 8 threads, the lock held before the timer),
  output `out/r_caseL_cuda_cost.out`.
- Direction: price every added instance's CUDA compile (case L at 32 cells above all) in both readers before choosing
  N and the worker layout; or keep case L at 32 cells out of the CUDA arm's per-kind loop (X is the suite's).

## Minor

### R-6 (Minor): the blast radius misses readers, and the metric rename escapes the removed-symbol tripwire into silent defaults

- Note: section 9 (lines 533-573), section 4.3 lines 331-336 (the tripwire's list), line 335 (`:rounding_class_*`
  renamed with no alias).
- Code, readers not in section 9: `test/suite/elements_tracking.jl:2047` (the strong-beam audit testset's
  `class_of = _cross_backend_rounding(...)`), :4357-4362 (testset "A Float32 magnet with every fringe computes in
  Float32 on both backends", `_cross_backend_bound(_cross_backend_rounding(op), Float32)`), :6482 (`cls(spec)` in the
  order-4 drift-kick testset beside :6486), :7277 (testset "A pole-face pair is left out only where it is the identity
  in exact arithmetic": `_cross_backend_rounding(d).ulp_bound == 8`), :10082-10139 (testset "Lattice cells track and
  stay symplectic": `metrics[:rounding_class_judged]`, `:rounding_class_note`); `validation/tracking_backend_consistency.jl:282`,
  :304, :323, :377 (the `_line_arm_class` callers reading `metrics[:rounding_class_judged]`, outside the cited ranges);
  `test/suite/cuda.jl:1656`, :1670 and `src/track/Track.jl:1023-1031` (the split class's `_cuda_split_at_point` calls
  `_within_cross_backend_point_beam`, which requires `n in _cross_backend_measured_particles()`, a function section 4.3
  removes, and reads the 10000-particle point section 10 removes, while the note keeps the split class "unchanged").
- Claim: the tripwire names `_rounding_class`, which does not match the metric keys `:rounding_class_judged` /
  `_violations` / `_note`; two readers take them through `get(..., default)`: `validation/tracking_backend_consistency.jl:501`
  (`get(result.metrics, :rounding_class_violations, String[])`: a missed rename silently empties the violations) and
  `validation/lattice_cells.jl:259` (`get(gpu.metrics, :rounding_class_judged, false)`).
- Reproduction: `grep -rn "get([^)]*:rounding_class_" src test validation`;
  `grep -nE "<the symbols of 4.3>" test/suite/elements_tracking.jl | awk -F: '$1<4375 || $1>5700'` (line list above).
- Also: `docs/design/gpu_line_segments.md:425` names `_cross_backend_judgement` (the split class's conditions), not in
  section 9's docs row; the theory note's edge names sit at :1044, :1049 and :1596 (the note cites :1045 and
  :1585-1587).
- Direction: add the rows above to section 9; put the old metric keys in the removal tripwire; say how the split class's
  point stops depending on `_cross_backend_measured_particles` and the 10000 point.

### R-7 (Minor): "each verified by the triage's three checks" is not what the cited outputs show for four families

- Note: section 3 lines 165-168 ("unit M's probe-only seams give the other 36 one, each verified by the triage's three
  checks (`M/m23_inventory.out`, 16 particles)"), the table's rows at lines 173-177, section 3 line 211 ("all 266
  routed"), U2's done-when line 624.
- Claim: the cited inventory does not verify the 36: `M/m23_inventory.out` ends with 14 NOREF rows (the four runtime
  rows, `rf modulated`, `linear6d particle tunes` and the composed line, both precisions), and its draw-seam column
  reads `crab modulated` "ok, but float leaves not BigFloat". M's later probes verify the runtime rows
  (`M/m3_runtime_rows.out`, "256-bit verified") and the radiation rows (`M/m2_n2000.out`), but the references of
  `rf modulated`, `crab modulated`, `linear6d particle tunes` and the composed line FAIL the leaf check (`float leaves
  not BigFloat: Float64 at line[1].rule.strength.sigma`, `... rule.phase[1].sigma`, `... source.groups[1].source`), so
  their nudge and 512-bit checks never ran and the section 3 table's numbers for them (4.54 / 4.15 pz; CPU 53.6 / 50.2,
  CUDA 152 / 55.1; 5.71 / 4.89) come from unverified references. The note's own lines 195-199 explain the leaf
  failure; the earlier sentence contradicts it.
- Reproduction: `tail -20 /tmp/claude-octopus-sn/M/out/m23_inventory.out`; `grep ROW M/out/m2_rfmod.out
  M/out/m2_n2000.out M/out/m3_particle_tunes.out` (the `ref=` field).
- Direction: say which families were verified (strong beams, runtime rows, radiation rows) and which wait for the
  widening through T; make U2's red-first list include the leaf check on `crab modulated` and the composed line.

### R-8 (Minor): the staging's independence is overstated (U1 needs U2's routes and U5's survival function)

- Note: section 11 lines 622-628 and 630 ("U1 and U2 in parallel"); section 3 lines 208-211 (a failing BigFloat build
  without a declared reason is red); section 6.3 line 433-435 (`_lattice_survives` read by every lattice-magnet
  declaration's guard).
- Claim: U1's done-when is its rounding testset green with X on every instance; without U2's seams 36 instance-precisions
  have no route and no `_no_exact_route` reason, so they are red by the note's own rule; U1 also writes U0's
  lattice-magnet declarations whose guards read `_lattice_survives`, which is U5's. And case L at 8 cells (a backlog row
  joining the set) reaches U1 before U4's C_A(P).
- Direction: order U2 before U1's green (or let U1 carry temporary no-route declarations that U2 removes, with the
  two-way tripwire), move `_lattice_survives` into U1 or U0's report, and say what U1 does with the line rows before U4.

### R-9 (Minor): the survival check's 0.4 is FX1's edge for another quantity

- Note: section 6.3 lines 427-436.
- Code: `src/elements/lattice_magnets.jl:2826-2850` (`_dk_design_departure`: the on-axis particle's max |px|, |h x|),
  :2868 (its edge `_ROUNDING_EDGE_DK_DESIGN_DEPARTURE`).
- Claim: the threshold 0.4 was calibrated (three quarters of the first dead value) for the on-axis particle's
  horizontal departure on FX1's grids; the note applies it to a new quantity (five probes, both planes, |h y| included)
  measured only on the dead list (Inf / 0.001-0.007) and two class points. It is not shown separating living from dying
  beams in both directions on FX1's grids, and at two passes the dead list's beam reaches 0.04 to 0.83 (section 6.2), so
  the turn count the rule picks (1 or 2) depends on where 0.4 falls.
- Direction: mark 0.4 as U5's measurement on FX1's grids (both directions, the `:exact` twin as control), as section 7
  does for C3o.

### R-10 (Minor): declared instances lose the untouched check for no stated reason

- Note: section 1 item 4, line 77 ("a declared class's bounds replace it on the class's instances"); section 4.1's
  struct (no untouched field).
- Code: today's declarations keep `untouched=(:pz,)` on every lattice-magnet class, the quarter turn and the
  drift-kick regimes included (`src/elements/lattice_magnets.jl:2760-2911`).
- Claim: a declared instance still runs its 256-bit reference (for its exact bound), so the untouched check is free
  there; dropping it removes today's structural claim (pz bitwise) exactly on the instances whose formulas are known to
  be fragile.
- Direction: keep the untouched check on declared instances, or state why not.

### R-11 (Minor): C3o's proxy is blind on gradient magnets, so its "must not warn" score is measured on dipoles

- Note: section 7 lines 459-497.
- Claim: a single combined-function magnet repeated is unstable in one plane, so nearly every gradient magnet of G1 is
  IND (both models lose the probe) and C3o, which needs the twin to keep the probe, cannot warn on it; the MNW set of
  G1 is its k1 = 0 rows (`N/warn_candidates.out`, e.g. `G1 | angle 0.1 k1 0.0 nst 1 | MNW`, every k1 != 0 row IND or
  ACC). U6's lattice test, the DBA ring, has (as described) its bends as the drift-kick bodies; if they carry no
  gradient, no gradient magnet is tested in a stable lattice.
- Direction: include a ring whose bends carry k1 (combined-function, as in the ESR translation) in U6's lattice test.

### R-16 (Minor): G is blind to the defects plan step 9d found, so X's instance set carries the coverage, and its row rule keeps branches, not the parameter ranges where the B's live

- Note: section 2 lines 136-140 (a row stays "where it activates a kernel branch, option or range no other row
  reaches"; each edge's inside and outside rows collapse to the outside row), section 6.1 line 394 ("G absorbs every
  violation R2 found").
- Claim (the brief's item 4, a concrete past defect): plan step 9d's R2-14, the `:exact` body off the curvature with a
  gradient, broke the curved body's class (128) CPU against CUDA by up to 9056 ulps; G passes all 124 of its
  instance-precisions (largest ratio 6.0: envT reaches 4100, the kernel amplifying its own rounding) and only X names
  35 of them B (`N/twins_join.out`). Plan step 8's FX-KR (the soft quadrupole fringe's cancellation, 16290 to 50770
  ulps from exact, caught by the face classes at 70-650 x their bounds; `docs/history/gpu_segments_2026_12_08.md:137-139`)
  is the same kind: X catches it, G need not. Both are parameter-range B's on a branch other rows already reach
  (off-curvature f with a gradient; va, vs != 0), as is R-2's moderate-eta strong beam. Under the row rule as written
  none of them would have earned a row (the branch is reached), and the edge collapse drops the inside rows that
  today pin the parameter near an edge. After the batch a configuration outside the set is protected by nothing (the
  contract judges G only), so the set's construction is the whole of X's reach.
- Direction: state the row rule in terms of the regimes the census found B or near the bound (a row per B regime and
  per parameter range within a factor 2 of C_A), not branches only, and keep the inside rows of every edge whose
  outside reads within a factor 2 of its bound.

## Info

- **R-12 (Info):** section 4.1 line 235 gives the near-round CUDA arm as "170 to 856": the CUDA arm's largest is 823
  (856 is the host-run Weideman, `M/m1_table.md`, "eta 0.002, exact drift"); section 4.2's table, "Float64: Weideman
  1.95 to 9.8": the CUDA arm reaches 9.44, 9.81 is the host run. The 4.1 table's envX "1.35 to 1.37" and every ratio
  of the last column check against `N/triage_b_ratios.out`.
- **R-13 (Info):** line 7-8 quotes "each backend within C_A = 64 x max(envX, 1) of the 256-bit result wherever a route
  exists" as the policy's words; the status block and section 6 of `rounding_policy.md` say it in two places
  ("... of the 256-bit result" / "wherever a 256-bit route exists"). The other quotations (todo row answers (3), (5),
  (8); HANDOFF section 8 answers (1)-(4); decision 6; the `AGENTS.md` standing decision) match their sources.
- **R-14 (Info):** section 3 line 181-182: `SQRTPI`, `SQRT2` are "Float64 literals shared by every arm and the
  reference": the kernel writes `T(SQRT2)`, `T(SQRTPI)` (`src/elements/strong_beam.jl:2115`, :2118), so a Float32 arm
  uses their Float32 roundings while the reference widens the Float64 literals: up to about half an ulp of the kick in
  Float32, invisible at C_A, but not shared. The widening through T (section 3) does not cover code constants.
- **R-15 (Info):** section 6.1 counts B on "35 (today's metric and a flat 64 ...)" without max(envX, 1); with envX up to
  1.58 a few of the 35 (65.9, 68.2, 70.3, 70.9) sit below 64 max(envX, 1). Labelled in the note; the census re-reads.

- **R-17 (Info):** question 4 (line 666-668) prices CI's CPU half at "about 1.4 min of 256-bit runs": that is the floor
  with every one of the 84 rows beyond 64 declared (`N/m5_declared_cost.out`: 86.4 s); with the strong beams alone
  declared it is 126.6 s, and both are this host's pinned timings, while CI's runner ran `mpi.jl` 61.3 min against the
  local gate's 27.0 (HANDOFF section 8). The shard's minutes are better read from the first CI run.

## Sound (each with its probe)

- **The 256-bit Faddeeva route is exact on the strong beams' whole domain.** Against MPFR's `erfc` on the imaginary
  axis (y from 1e-12 to 5229): worst 2^-256.4 at p = 256 and 2^-512.5 at p = 512; against Laplace's continued fraction
  at 2048 bits on the upper half plane, |z| 14.5 to 5229 (the instances reach 5229), every argument from the real axis
  to the second quadrant: worst 2^-256.2 at p = 256 (where the fraction converged; it does not on the real axis at
  |z| 14.5 to 15, covered by the next check); against the Taylor series at 1536 bits on and near the real axis across
  R_A (x 0 to 26): worst 2^-256.1 at p = 256 and 2^-512.4 at p = 512. No instance calls w in the lower half plane
  (`lower = 0` on all 54 rows of `M/m1_n2000.out`). `probes/r_faddeeva_second_method.jl`, `out/r_faddeeva_second_method.out`.
- **The PSD seam.** A Cholesky of `cov + tol I` (`check = false`, `issuccess`) gives the eigenvalue form's verdict on
  2x2, 4x4, 6x6 Float64 and Float32 covariances with the smallest eigenvalue at +1, 0, -0.5, -1.01, -2, -100 tol, differs
  only at -0.99 tol on one 4x4 (the eigensolver's own rounding at the edge), runs in BigFloat where `eigvals` throws, and
  carries a ForwardDiff dual (F-121's open question in the note: it does, ForwardDiff 1.5.0). `probes/r_cholesky_psd.jl`,
  `out/r_cholesky_psd.out`.
- **The faces' b0 + kn[1] against PTC.** Both copies on this host read as the note says: `POTTILT%K(1)=POTTILT%B0+POTTILT%K(1)`
  (`madx-5.03.06/libs/ptc/src/Sn_mad_like.f90:1626`, `bmad-ecosystem/forest/code/Sn_mad_like.f90:1716`, Bmad at
  `b41ae6e`); `fringe_TEAPOTr` (`Sh_def_kind.f90:11267-11377`) calls `FACE(EL%P,EL%BN,...)`, `FRINGE_dipole(EL%P,EL%BN,...)`,
  `WEDGE(...,EL2=EL)`; `FACER` reads `BN(1)` (:3746-3748), `FRINGE_dipoleR` `B=EL%CHARGE*BN(1)` (:3800), `wedger`
  `B1=...EL2%BN(1)` (:13020), `SSECH1R` (:10467-10486) takes `Sprot` under `EL%DRIFTKICK` and `SSEC` otherwise, `EDGER`
  reads `BN(1)` (:4255, :4259-4260), `MULTIPOLE_FRINGER`'s `J==1.AND.EL%BEND_FRINGE` keeps `AN(1)` only (:3471). Every
  reader of `_bend_strength` in `src/` is named in section 8 (`lattice_magnets.jl:1785`, :1789, :1840, :2665; the
  compile's `_face_pair_is_identity` call at :3220 through :1785); `test/suite/elements_tracking.jl:7657` reads it in a
  comment only.
- **Case L at a length M did not run** (64 cells, nst 1): k needed 3.1 to 4.9 in the steady scale, both precisions,
  within 16 (`out/r_caseL_unchosen.out`, rows A).
- **The strong beams' per-algorithm distances reproduce on instances M did not choose:** the elliptic 60 x 20 um and
  the flat 200 x 3 um beams read host `erfcx` 0.21 / 0.11 of C_A max(envX, 1), the device's Weideman 7.5 / 6.3, BBSCL's
  table 3.7e4 / 2.5e4, Float32 all within 0.21 (`out/r_strong_unchosen.out`); the elliptic family's split (host fits,
  device does not, G fails at 36-75 x envT) holds.
- **Numbers traced:** the 4.1 table's last column against `N/triage_b_ratios.out`; section 4.2's families against
  `M/m1_table.md` (but R-12); the case-L k values 5.5 / 6.2 / 6.9 and the 32-cell witness (740 today, 83 causal, 299,
  496) against `N/caseL_causal_scale.out` and `M/m4_n2000.out`; 88.1 / 105 against 110 / 110; section 6.1's 35 of 124
  and ratio 6.0 against `N/twins_join.out`; section 10's 15 / 19 min arithmetic and "envT under 8 s" against
  `M/m5_totals.out`, `M/m5_summary.out`, `N/m5_declared_cost.out`; the counts of section 4.3 (194 rows, 81 / 28 / 11 / 2;
  28 methods; 60 + 5 + 5 = 70 constructor calls; 28 edges and the template) by grep and `N/census_634d7d3.out`.
- **Blast radius anchors** spot-checked in `Track.jl`, `Contracts.jl`, `lattice_magnets.jl`, `strong_beam.jl` resolve to
  the code the note names (R-6 lists what is missing).

## Not verified

- The untouched check (not prototyped by the note; not by me).
- The CUDA arm on R-4's sliced line (CPU only), and whether R-4's mechanism is the intermediate scale alone (see the
  diagnosis outputs).
- C3o on the independent grids (U6's), the DBA ring, order 2.
- The draw seam under a `ScopedValue` with the CPU route's worker tasks (M used a global `Ref`).
- The turn-table digest over Float64 values and the widening through T in `src/` form.
- R2-14's mechanism; the Float32 off-h dipole on the device.
- The gate's minutes on a real eight-worker gate.
- Section 7's candidate table (N's `warn_candidates.jl` not re-run; its SW / MNW / ACC / IND classes read from its
  output only) and "on R1-1's case it names 3".
- The drawing route's draws: read from M's outputs only (both arms 1.4 to 4.5 ulps from the shadowed reference on the
  verified radiation rows; `rf modulated` and `crab modulated` unverified, R-7), not re-run.

## Summary

- **Major (5):** R-1 the lens witness R1-1 passes X under the note's own steady scale (3.3-3.6 ulps); R-2 the Float64
  near-round B runs to eta about 0.1 (host erfcx 1.45 / 1.19 / 1.08 / 0.997 of the bound at 0.02 / 0.03 / 0.05 / 0.1)
  with no instance between 0.01 and 0.98, and Float32's "every algorithm fits" fails for the host-run Weideman at eta
  0.05 / 0.07; R-3 G judges a line holding a declared member, yet fails on two of the elliptic class's own instances
  (36 x, 75 x envT); R-4 the per-pass rule `16 sqrt(P)`, P in specs, goes red on case L with order-4 magnets (k 22.5 /
  26.6 sliced, about 16 unsliced) at 16 cells; R-5 the gate estimate omits the added lines' CUDA compile (case L at 32
  cells 270 / 374 s per precision), which puts the rounding worker on the critical path and the backend script near its
  guard.
- **Minor (8):** R-6 blast-radius gaps and the metric rename's silent `get` defaults; R-7 the "each verified" claim;
  R-8 staging dependencies (U1 on U2 and U5); R-9 the survival check's transplanted 0.4; R-10 declared instances lose
  the untouched check; R-11 C3o's proxy blind on gradient magnets; R-16 G blind to R2-14 / FX-KR, the row rule keeps
  branches, not parameter ranges.
- **Info (5):** R-12 to R-15, R-17.
