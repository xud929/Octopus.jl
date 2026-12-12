# Reviewer RV2: leads on the rounding simplification batch, second review pass (2026-12-12, read-only)

The batch's second independent review (`docs/design/rounding_simplification.md`; scope approved by the owner on
2026-12-12, `docs/HANDOFF.md` sections 3 and 8: "one reviewer over U3, U5 and the fixes, with the neighbour audit of the
w(z) (both backends, the ForwardDiff rule, the near-round path) and of the Forest-Ruth helper and the misaligned
identity"). Format of `docs/comprehensive_audit.md` and of the first pass's
`../simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md`: each lead with its id, severity, the note's or brief's
line and the code anchor, the claim, the reproduction and its output, the suggested direction (never a patch). Probes in
`probes/`, outputs in `out/` (first lines of each: the command, the pinning, the tree, the GPU's co-tenants). Every Julia
run through `result/simplification_batch_s3_2026_12_12/bin/jl-RV2` (a depot of its own) by `probes/run_logged.sh`,
`numactl --cpunodebind=1 --membind=1`, with a scratch environment holding ForwardDiff stacked on the load path; the
threads each output's first line names. Part 1 (U3 and U5) on tree `df4f7f0`, the session's base; no file outside this
directory changed. Every `@eval` named below ran in its probe's process only.

## Summary

| id | severity | one line | unit |
|---|---|---|---|
| RV2-1 | Major | The "Float64-accurate" w(z) reads up to 23.5 eps (30.6 at a random point) in Johnson's continued fraction at 20 <= \|z\| < 160 with y above about 20 (his fitted term count 4 or 5), a zone none of U3's grids and no instance of the set reaches, and the zone the near-round Float64 switch evaluates at its outer edge: with one more term (the zone then 1.48 eps) the validation's observed Float64 conditioning factor falls from 40.53 to 3.84 (its outer exact response error 2.04e-11 -> 1.93e-12), so the factor 64 calibrates the fraction's truncation, and the script's floor turns red; a near-round beam read to 6 sigma reads 23.5 -> 8.4 ulps | U3 (pre-existing in both old algorithms) |
| RV2-2 | Minor | The ForwardDiff rule's dw/dz = -2 z w + 2i/sqrt(pi) cancels as \|z\| grows: 155 to 605 eps at eta >= 0.2, 4.1e3 at eta 0.05, 2.1e5 at eta 0.001; the kick's Jacobian 42 eps of each entry's scale at eta 0.2 and 8.3e4 at eta 0.001, against 28 to 224 eps for the derivative of the approximant itself | U3 (the rule predates it) |
| RV2-3 | Note | The near-round calibration: the theory note's section on the factors still quotes the old 61.937 / 4.948; after U3 the measured outer conditioning is 40.5 / 2.945, the gate's floor moved to 0.25, and U3's halving trial shows the Float32 factor no longer locates the balance the derivation says it does (the Float64 one is RV2-1's truncation) | U3 |
| RV2-4 | Note | The Forest-Ruth source tripwire sees one spelling (`Upper(_FR_..)` on a line with no backtick): `convert`, `oftype`, a Float64 constant times a T step, a lowercase type expression and the constant inside an expression pass it; src/ holds none today | U5 |
| RV2-5 | Note | The near-round declaration's B is the w's own 2 to 4 eps amplified by the difference: with the 256-bit w correctly rounded the set's near-round rows read 2.3 to 7 times less (eta 0.02: 144.1 -> 30.6 ulps; worst 43.8, under C_A = 64), so the declaration's bound moves with any change to w (F2's re-derivation, F6's Float32 w) | U3 / F2 |
| RV2-6 | Note | On the base the reference's verification runs on the beam's first 16 particles and a reference narrowed on a branch none of them reaches verifies while X passes the arm's defect there (150.8 ulps red -> 11.84 green); F1's spread sample (`c635477`) reaches the beam's extent and catches the branch-narrowed witnesses tried; a branch reached by fewer particles than the sample's spacing stays possible in principle | U1a / F1 |
| RV2-7 | Note | (F5, measured on `b576193`) Under the 0.1 m loss rule the large-step warning's remedy for a rectangular drift-kick bend at order 2 grows with angle and length (nst 13 to 62 on L 1 and 2 m, 0.6 to 1.7 rad; 2 to 4 for the sector bend) and passes the search's 64 on L 3 m from 1.3 to 1.7 rad ("no nst up to 64", 7 of 45 magnets), falling again from 1.8 rad where the twin loses the probe itself: loud, but no nst helps there | F5 |
| RV2-8 | Minor | (the integration of F1 and F2) F2's per-coordinate declared bound edits the reader's G and `_rounding_g`'s `db` lines on the base; F1's `50a0be3` moved G into `_rounding_g`, whose line still reads the two-argument summary bound (and X's line and the walk too): a resolution that keeps it passes every test (F2's merge testset reads X's notes only) while G bounds a coordinate by a cause that does not name it. RESOLVED: on F1's branch rebased on F2 (`503f993`) and on `main` with F1 landed (`dc48685`: the walk, X and G per coordinate, `rounding_reader.jl:121, :650, :842`) | F1 / F2 |
| RV2-9 | Major | (F2, `2818aee` = `1782a0b` rebased) Five narrowed guards leave a B undeclared just outside their new edges, on magnets F2's scans did not use: a 3 m quadrupole pitched 0.7e-4 in x and y reads z 551 ulps against 66.3, a 2 m sextupole pitched 5e-5 173 against 64, a near-round beam at eta 0.085 90.5 against 80.2, a Float32 octupole offset 0.45 mm 77.6 against 76.0, a drift-kick body of skew content 0.025 py 79.1 / 86.1 against 67.6 (Float64 / Float32), and F2's own many-steps magnet (1 m, 0.1 rad, drift-kick, order 4) at 5 of 7 step counts between its scan points 48 and 64 (1.80 of the bound at nst 56; stronger bodies from nst 40 or 48): red on F2's tree, declared and green on the base; on `main` at the suite's N = 400 the same (the pitched quadrupole 8.3 times its bound, the sextupole 2.7, eta 0.085 1.04, the skew body 1.24 / 1.14, F2's own magnet red at 6 of 7 step counts; only the octupole green at that N); the B is not monotonic in the pitch or the step count; the solenoid and patch edges read green on the instances tried | F2 |
| RV2-10 | Minor | (pre-existing; `main` `9c6fba8`) Every lattice-magnet declaration is gated on survival at 3 turns while a row's turns are the survival check's (F4 pins 14 rows below 3): an `:exact` sbend of nst 48 surviving 2 turns reads x 79.6 ulps against 64 at its 2 turns, undeclared and RED; with the gate alone bypassed the many-steps cause declares it, green. No set row red today | U0 / F4 |
| RV2-11 | Note | (F4, test structure) One row off its pinned turns makes `_rounding_instances` throw, so every testset of its rounding file errors at its first read of the set and no row is judged (F4's own synthetic defect: 6 of 6 Float32 blocks errored, 0 of 274 rows read); loud, but a second red in the file stays hidden until the pin is fixed | F4 |
| RV2-12 | Minor | (F1's G with F2's declarations, F2's finding (3)) G's envT moves inputs one ulp; where a coordinate is quantized by a large intermediate (a pitched sextupole's px at ulp(0.01) = 512 ulps of its scale) envT reads 0 or a quantum by chance: Float64 N 400 envT 0 / 0 / 512, G RED (757 / 1254 ulps against 32); N 2000 and Float32 envT 512 and up, green; the CPU-CUDA difference 1.5 to 3.5 quanta in every reading | F1 / F2 |
| RV2-13 | Note | (F6, `7cb584a`) Small edges off the kick's path: `(Inf, Inf)` gives 0 in Float32 and NaN in Float64 against the comment's "as the Float64 path"; the reflection below the real axis holds two device double multiplies (the device sin and cos) against the public "no Float64 operation" and reads 2 ulps device against host; the host-IR test reads the helpers only while they inline. Accuracy (0.488 eps on RV2's grids), device IR (0 double ops on the kick) and the near-round validation confirmed | F6 |

Counts: 0 Critical, 2 Major, 4 Minor, 7 Note (RV2-7 to RV2-13 from part 2; RV2-1 first committed as Minor, raised when the near-round calibration was read with the fix; RV2-6 first committed as Major against the base's sample, then measured on F1's commit). Sound (re-verified, "Checked and found sound" below): the
256-bit w on its switches; the Float64 and Float32 functions at every zone edge and in the far field; the near-round
validation; the callers; the Forest-Ruth helper's sites, set and numbers (U5's case L reproduced, and the improvement
holding off case L's power-of-two step); the applied steps' per-step defect measured and harmless; the drift-kick
design's set; the misaligned identity on every route the brief names.
Part 2 (the fix units, on `main` as each landed, all six by `e50a223`): F1 resolves RV2-8 and its nudge still catches
RV2-6's band witness; F3's widening and knob fix read sound; F4's pins and stream ids sound (RV2-11 a test-structure
Note); F5's warning sound (RV2-7 a Note); F6's Float32 w confirmed on every claim RV2 measured (RV2-13 small edges);
F2's merge, bounds tripwire and declarations' tests sound, its narrowed guards RV2-9 (Major), its findings (1) to (3)
checked (RV2-12 from (3)). The integrated tree's rounding files: Float64 ok (10 units, 3384 passed, 0 exactly-once
violations); Float32 ok (6 units, 3269 passed, 0 exactly-once violations); the section at the end.

## Major

### RV2-1 (Major): Johnson's fraction with his fitted term count is not Float64-accurate at 20 <= |z| < 160, where the near-round switch evaluates

- Note / brief: the owner's answer 8 of the simplification note ("one w(z) accurate to Float64 on both backends");
  U3's report and `faddeeva_w_upper_reim`'s docstring ("in Float64 at most 4.1 eps on unit M's 2508-point grid ... 6.8
  on a 120801-point sweep of [0, 60] x [0, 20] and 2.3 on a ring of |z| from 40 to 1e300"); the suite's testset "The
  Faddeeva function both backends evaluate: one algorithm, Float64-accurate" (`test/suite/elements_tracking.jl:4493`,
  24 points, bound 8 eps); `docs/todo.md`, "Small observations of the simplification batch's second session", item (10)
  (U3's account of where the fraction is not machine-precise: near x = 6 with y < 1, and its two shortcuts, "both
  handled").
- Code: `src/math/SpecialMath.jl:386-422` (`_faddeeva_w_cf_reim`: `nu = floor(3.9 + 11.398 / (0.08254 x + 0.1421 y +
  0.2023))`, Johnson's fit, which the Faddeeva package sizes for about 1e-13 relative), reached from
  `faddeeva_w_upper_reim` (:338) where `y > 7`, or `x > 6` with `y > 1`, ...
- Claim: on |z| in [5, 3e4) x 91 angles (`out/rv2_w_cf_region.out`, (a)) the function is within 2.8 eps below |z| = 20
  and from 160 up, but reads up to 10.1 eps in [20, 40) (114 of 1183 points above 4.1), 23.5 eps in [40, 80) (209 of
  1092 points above 4.1; at (46.3, 44.7), nu = 4) and 4.7 in [80, 160); a random point reads 30.6 eps at (31.2, 53.6)
  (`out/rv2_w_accuracy_base.out`, (1)). U3's grids miss it: its sweep stops at y = 20 (nu = 5 there), its ring takes
  |z| = 40 and 100 at its own angles, the suite's 24 points none. It is not U3's regression: the base host's
  `erfcx(-im z)` computes the same fraction in the Faddeeva package and reads the same 23.47 eps at the same point
  (`out/rv2_w_cf_terms.out`). One more term (nu + 1) takes the zone to 1.48 eps (nu + 2 and nu + 4 the same), at 14 to
  25 ns a call there (host, one thread). By U3's own standard (it rejected N = 38 at 9.8 eps) this is the one zone
  where "one Float64-accurate w" does not hold.
- What reaches it: |z| is about r / (2 sqrt(eta)) in units of sigma, so the zone is a near-round beam's tails (a
  particle at 6 sigma sits at |z| 60 for eta = 0.0025). The instance set does not reach it: the reader's beam
  (`_contract_default_initial_rep`) stays within 1 sigma of the near-round rows' 100 um beam (max |x| / sigma 1.0,
  |y| / sigma 0.8), so the largest |z| any row hands w is 28.5 (eta 5e-4), 20.1 (eta 0.001), below 15 for eta >= 0.002
  (`out/rv2_w_instance_reach.out`); every one of the set's 15 Float64 strong-beam rows reads the same to the digit with
  nu + 1 (`out/rv2_w_nearround_rows.out`; the `@eval` checked to take effect: w at (46.32, 44.73) 23.1 -> 0.27 eps).
  The same beams made narrow (sigma 100/6 um, the reader's beam then reaching about 6 sigma) read, worst px / py over 3
  turns in ulps of the element-boundary scale, tree against nu + 1: eta 0.001 23.52 -> 8.41, eta 0.005 11.07 -> 11.07,
  eta 0.02 10.75 -> 10.75 (`out/rv2_w_reach_rows.out`). The kick on a grid to 12 sigma (`out/rv2_w_cf_region.out`,
  (b)), in eps of each component's largest |K|, the tree against w correctly rounded: eta 0.001 x 260 / y 292 against
  63 / 61; eta 0.01 58 / 125 against 15.5 / 15.9; eta 0.05 23 / 62 against 4.7 / 8.6; eta 0.2 11.6 / 27.6 against 2.3 /
  4.6. Every reading stays inside X's bound (C_A >= 64): nothing in the instance set is red, and nothing in it would
  see a regression in the zone either.
- Where it matters: the near-round switch. In Float64 the elliptic (exact) side of the blend runs at eta 2.2e-4 to
  4.4e-4, where |z| is 24 to 34 per sigma of the particle's radius: the fraction's zone. `validation/near_round_gaussian_
  transition.jl` run with nu + 1 (`probes/rv2_near_round_cf_plus1.jl`, the fraction redefined before the script's main
  block; `out/near_round_transition_cf_plus1.out`) against the tree (`out/near_round_transition_base.out`), Float64: the
  outer exact response natural-scale error 2.04e-11 -> 1.93e-12, the observed outer conditioning factor 40.53 ->
  3.84, the max response relative error 1.24e-8 -> 3.63e-9 (natural-scale 2.22e-11 -> 1.21e-11); the max force
  relative error 8.157838662928076e-12 and the CUDA parity unchanged; the outer series response error 4.56e-11 now
  23.6 times the exact side's. The script then exits 1: "near-round outer conditioning factor drifted from its
  calibration: Float64 observed 3.8381032011065885 against nominal 64.0" (ratio 0.06 under the 0.25 floor). So the
  Float64 factor 64 ("conservative rounded calibration values", the theory note; U3's remeasured 40.53) calibrates
  Johnson's truncation, not the Faddeeva difference's conditioning the derivation balances: by the note's own
  balance the outer edge would sit at (3.84/64)^(1/4) = 0.49 of its place, the series' (3/8) eta^3 remainder there 8
  times smaller. The Float32 numbers do not move (2.945, its rounding dominates).
- Reproduction: `probes/rv2_w_cf_region.jl`, `probes/rv2_w_cf_terms.jl`, `probes/rv2_w_accuracy.jl`,
  `probes/rv2_w_instance_reach.jl` with `probes/rv2_cf_plus1.jl`, `probes/rv2_w_nearround_rows.jl`,
  `probes/rv2_w_reach_rows.jl`, `probes/rv2_near_round_cf_plus1.jl` (outputs of the same names in `out/`).
- Direction: give the fraction a term count sized for Float64 (nu + 1 measured here; or a refit of Johnson's
  constants for about 2 eps), measure it on a grid covering every angle at 20 <= |z| < 160, add a point of the zone
  (e.g. (46.3, 44.7)) to the suite's testset; in the same change re-calibrate the Float64 near-round factor on the
  fixed w (the script's band is red otherwise) and re-read the near-round declaration (RV2-5) and the theory note's
  section 10 (RV2-3); give the instance set one near-round row whose beam reaches the tails (a narrow strong beam, as
  `rv2_w_reach_rows.jl` builds). F6's Float32 function (landed) does not use the fraction (the asymptotic series above
  |z| = 6, at most 0.488 eps on RV2's grids): the lead is Float64's alone, unchanged on `main` `e50a223`.

## Minor

### RV2-2 (Minor): the ForwardDiff rule's derivative loses digits as |z| grows

- Brief: "the ForwardDiff rule (a dual argument: which method does it reach, is its derivative the derivative of the
  function it differentiates, at what accuracy)".
- Code: `ext/OctopusForwardDiffRules.jl:23-32` (`faddeeva_w(::Complex{Dual})`: the primal `faddeeva_w(zv)`, the
  derivative `dw = -2 zv w + 2i/sqrt(pi)`), reached by the host kick's `faddeeva_w(z1)` with a dual argument
  (`src/elements/strong_beam.jl:2003`; `which` names the rule in both precisions, `out/rv2_w_accuracy_base.out`, (3)).
- Claim: the rule differentiates the exact w, not the function whose value it returns (the primal is U3's
  approximant), and forms the derivative by a difference that cancels as |z| grows (w ~ i/(sqrt(pi) z), so -2 z w and
  2i/sqrt(pi) agree to 1/(2 z^2)). Against the exact w'(z) in 256 bits on the beam grid (particles to 12 sigma) the
  rule reads 155 to 605 eps for eta 0.2 to 0.999, 4.1e3 at eta 0.05 (|z| 22), 1.7e4 at 0.01 (|z| 35), 2.1e5 at 0.001
  (|z| 64); Float32 the same pattern (2.0e3 eps of Float32 at eta 0.05). A dual pushed through
  `faddeeva_w_upper_reim` itself (the approximant's own derivative) reads 28 to 224 eps. The kick's 2 x 2 Jacobian by
  ForwardDiff, in eps of each entry's largest |J| on the grid: 5.8 to 17 for eta >= 0.5, 42 at 0.2, 259 at 0.05, 2.3e3
  at 0.01, 8.3e4 at 0.001 (Float32: 86 eps at 0.05); with w correctly rounded the Jacobian still reads 5.5e3 at eta
  0.001 (`out/rv2_w_cf_region.out`, (c)): the formula, not the w. Pre-existing (the rule's primal was `erfcx` before
  U3); physically small (8.3e4 eps is 1.8e-11 of the Jacobian's scale; linear optics at a closed orbit near z = 0 are
  untouched); no test states the rule's accuracy.
- Reproduction: `probes/rv2_w_accuracy.jl` (section (3)), `probes/rv2_w_cf_region.jl` (section (c)).
- Direction: form w' without the cancellation where |z| is large (from the continued fraction's or the asymptotic
  form's own derivative, or by pushing the dual through `faddeeva_w_approx_reim`, generic and 224 eps at worst here),
  or state the rule's accuracy in its comment.

### RV2-10 (Minor, pre-existing; measured on `main` `9c6fba8` and on F2's `2818aee`): a magnet surviving fewer than 3 turns has no declaration at the turns it is read

- Note: section 6.3 (the survival check: "a declared bound never reads over a dying beam") and the owner's answer 5 of
  2026-12-11 (an instance's turns are the largest count up to 3 it survives); F4's turns table (`fbcf4e4`), which pins
  14 rows per precision below 3 turns.
- Code: `src/elements/lattice_magnets.jl:2672`,
  `_lattice_survives_declared(op::LatticeMagnet) = _lattice_survives(op, 3) <= _LATTICE_SURVIVAL_THRESHOLD`, read
  first by every lattice-magnet declaration (`_declared_class`, :2688, `_lattice_survives_declared(op) || return
  nothing`); `src/contracts/rounding_reader.jl:789` (`_rounding_survival_turns`: the row's turns are the largest t <= 3
  with `_lattice_survives(m, t) <= 0.25`), and the reader judges those turns (`test/suite/common.jl:385`,
  `turns=max(inst.turns, 1)`).
- Claim: the declaration's gate reads survival at 3 turns whatever turns the instance is read at, so a magnet whose
  row stops at 2 (or 1) turns can never carry a declaration, and a B it shows in the turns it survives is red with the
  reader's "rewrite the formula ..., or declare" while declaring is impossible by construction. Measured on an `:exact`
  sbend (L 3, angle 0.3, k1 1, nst 48, order 4, Float64; `probes/rv2_survival_gate.jl`,
  `out/rv2_survival_gate_base.out`, `main` `9c6fba8`, CPU arm, N = 2000): `_lattice_survives` 0.0008 / 0.0161 / 0.326
  at turns 1 / 2 / 3, derived turns 2; no declaration as built; read at its 2 turns, RED: x 79.6 ulps against C_A(2)
  max(envX 0.744, 1) = 64. With the gate alone bypassed (`@eval` of `_lattice_survives_declared` returning true, this
  process only) the many-steps cause declares it (`_DECLARED_MANY_STEPS` 32 on the base) and the same reading is
  green (x 44.7 / 79.6, px 77.7 / 81.6 ulps at t1 / t2, against 4096). On F2's tree the instance is undeclared twice
  over (the gate, and nst 48 below F2's Float64 edge of 64; `out/rv2_guard_edges2_f2.out` and `_base.out`, the first
  row, both RED). No row of the set is red today: the 14 rows below 3 turns pass X undeclared (the suite's rounding
  files, F4's report), so the gap shows only when a row's B lies in the turns it survives. The two consumers of the
  survival check also read it through different routes: the turns through F4's `_ROUNDING_SURVIVAL` hook, the gate and
  the survival-edge row's bisection (`rounding_reader.jl:952`) through `_lattice_survives` directly.
- Direction: gate a declaration on survival over the turns the reader judges (the reader knows them; the gate could
  take them, or `_declared_class` could be asked at the row's turns), keeping "a bound never reads over a dying beam";
  or state in the note's section 6.3 that a magnet surviving fewer than 3 turns is judged by X alone, so its B must be
  within C_A or the row removed; and read the survival through one route.

## Note

### RV2-3 (Note): the near-round calibration's numbers and meaning after U3

- Brief: "does U3's floor move from 0.4 to 0.25 in `validation/near_round_gaussian_transition.jl` hide a calibration
  that no longer means what it says?"
- Code: `validation/near_round_gaussian_transition.jl:520-540` (the band `0.25 <= observed / nominal <= 2.5`);
  `src/elements/strong_beam.jl:1727-1741` (`_near_round_conditioning_factor`, 64 / 8); the theory note
  `docs/theory/near_round_bassetti_erskine_switch.md:791-795` and :1172-1185.
- Claim: reproduced on this tree (`out/near_round_transition_base.out`, exit 0): observed 40.53 (Float64) and 2.945
  (Float32), ratios 0.633 and 0.368; at the Float32 outer edge the series' response error is 3.39e-5 against the exact
  side's 8.79e-6 (the balance the switch is sized for is off by 3.9), in Float64 4.56e-11 against 2.04e-11. The
  factor is the derivation's C_BE ("balancing the leading covariance-response remainder (3/8)eta^3 against
  C_BE(T)eps(T)/eta"); with the measured C the balance would move the Float32 outer edge to (2.945/8)^(1/4) = 0.78 of
  its place, but U3 measured the factor 4 (the edge at 0.84) and found the force error and the outer gap worse
  (`../simplification_batch_s2_2026_12_11_evidence/U3/out/u3_near_round_calibration.out`): the constant now places
  the switch where it measures best, not where the derivation's balance puts it, and the band's floor at 0.25 leaves a
  margin of 1.47 under today's 0.368. The theory note's section on the factors still reads "the dense validation sweep
  measures effective conditioning factors 61.937 for Float64 and 4.948 for Float32" (the later "Remeasured 2026-12-11"
  paragraph has the new numbers), and its table's "estimated response error at eta_1" (3.22e-11 / 2.39e-5) is the old
  evaluator's. Partly in the ledger already (small observations of the second session, item (9)); F6's Float32
  evaluation moves the Float32 numbers again. The Float64 factor's measured value is not the difference's
  conditioning but the continued fraction's truncation: with one more term it reads 3.84 and the band is red (RV2-1).
- Direction: when F6 lands, re-measure and restate the factors as an empirical switch position (or re-derive the
  balance against what the measurement shows), update the section's numbers, and re-centre the band on the observed
  ratio rather than lowering its floor again.

### RV2-4 (Note): the Forest-Ruth source tripwire sees one spelling

- Code: `test/suite/elements_tracking.jl:6136-6151` (the testset "The Forest-Ruth coefficients are one set consistent
  in the working precision, formed in one place": the code lines of src/ matching `(?<![\w.])[A-Z]\w*\(_FR_[DK][12]\)`
  and holding no backtick must be exactly the helper's two).
- Claim: run on synthetic code lines (`out/rv2_fr_tripwire.out`), the predicate sees `T(_FR_D2) * hstep` (the base's
  spelling) and misses `convert(T, _FR_D2)`, `oftype(hstep, _FR_D2)`, `_FR_D2 * hstep` (a Float64 constant times a T
  step: promotes a Float32 kernel to Float64), `eltype(x)(_FR_D2)`, `T(_FR_A * _FR_D1)`, `T(1 - 2 * _FR_K1)`, and any
  code line carrying a backticked comment. src/ holds no such site today: its code lines naming `_FR_` are the five
  constants, the helper's two conversions and three Float64 regime or guard quantities (`rounding_reader.jl:977`,
  `lattice_magnets.jl:2577` and `:3169`).
- Direction: derive the tripwire from the helper's callers instead (every order-4 branch, found by the `ORDER == 2`
  / `integrator_order == 2` split, calls `_forest_ruth_coefficients`), or widen the predicate to any code occurrence of
  `_FR_[DK][12]` outside the helper and an allow-list of the regime quantities.

### RV2-5 (Note): the near-round declaration's B is the w's own error, amplified

- Note / brief: section 4.2 (the near-round B "declared apart, in Float64", its cause the Faddeeva difference's
  cancellation); F2's brief (the near-round bound re-derived 8192 -> 1024 from the census's worst 145.6 ulps); the
  owner's answer 1 to F6 (a Float32-accurate w).
- Code: `src/elements/strong_beam.jl:1213-1225` (`_declared_class(::GaussianStrongBeam)`, eta below 0.2);
  `src/math/SpecialMath.jl:334-369` (the Weideman form, 4.1 eps).
- Claim: the instance set's near-round beams read at N = 2000, 3 turns, CPU arm, worst px / py in ulps of the
  element-boundary scale, the tree's w against the 256-bit w rounded to Float64 (a correctly rounded w, `@eval`):
  eta 0.001 101.4 -> 43.8; eta 0.005 132.0 -> 43.0; eta 0.02 144.1 -> 30.6; eta 0.05 89.3 -> 19.5; eta 0.2 59.5 ->
  10.0; eta 0.5 (undeclared) 35.1 -> 5.1; the same beams at 6 sigma reach 23.5 / 11.1 / 10.8 / 12.8 / 30.6 / 16.4 ->
  5.0 / 5.9 / 6.1 / 4.6 / 5.6 / 3.6 (`out/rv2_w_reach_rows.out`). Two thirds to six sevenths of every near-round
  reading is the w's own 2 to 4 eps carried through the difference w(z1) - B w(z2); with a correctly rounded w the worst
  near-round row reads 43.8 ulps, under C_A = 64 (any envX), so the rows would pass X with no declaration. The
  cancellation the declaration names is the amplifier; the w's error is what it amplifies.
- Reproduction: `probes/rv2_w_reach_rows.jl`, `out/rv2_w_reach_rows.out`.
- Direction: for F2's re-derivation and the declaration's `why`: say that the bound measures the w's accuracy through
  the difference (and so moves with any change to w, F6's Float32 one included); for the owner, the price of removing
  the Float64 near-round declaration is a w within about 1 eps where the kick evaluates it (the measured floor here),
  not a new near-round algorithm.

### RV2-6 (Note, measured on the base and on F1's commit): a narrowing on a branch the verification's particles do not reach

- Note: section 1, item 3 ("It counts only when verified to have run in 256 bits ... a failed verification is red by
  name (a narrowed data path)"); F1's brief, item 1 ("one input coordinate at a time at two step sizes ... RV tried ...
  on 16 particles"), the lead RV-2 it fixes.
- Code: `src/contracts/rounding_reader.jl:243-283` on `df4f7f0` (`_verify_exact_reference`: `n = min(16, ...)`,
  `_rounding_prefix(base, n)`: the nudge and the 512-bit run take the beam's first 16 particles; X judges all 400 or
  2000).
- Claim: a 256-bit method narrowed on a branch (a region of its argument) is invisible to any check that runs on
  particles that do not reach the branch. Witness, the set's elliptic strong beam (60 x 20 um, eta 0.8), Float64, CPU
  arm, 400 particles, 1 turn: the first 16 particles hand w at most |z| = 1.369, all 400 at most 3.028; with the cut at
  2.198, 0 of the 16 and 178 of the 400 reach the branch. (a) genuine: verified, 0 violations, worst px / py 11.84 ulps;
  (b) the arm's Float64 w given a relative 1e-11 defect beyond the cut, the reference genuine: 1 violation, 150.83 ulps
  (X sees the defect); (c) the same arm against a reference whose `faddeeva_w(::Complex{BigFloat})` takes the arm's
  Float64 function beyond the cut (RV-2's narrowing on a branch): **verified true, 0 violations, 11.84 ulps**. On the
  base this is RV-2 again (its nudge is blind anyway); it is stated here because F1's briefed form keeps the 16
  particles, and branches with a Float64-grade path exist in the 256-bit code today (the BigFloat w's non-finite
  argument takes the Float64 method; the round Gaussian's series below u = 0.01 is Float64-grade, a declared floor; a
  future method's fallback is the case the verification exists for).
- On F1's commit `c635477` (exported before integration; `_rounding_check_sample`: 16 of the particles the reference
  keeps, at evenly spaced indices): the contract's beam is a sinusoid in the particle index, so the spread sample
  reaches the beam's largest |z| (3.028 in the sample and in the beam: a cut above it leaves no particle, and nothing
  to miss, `out/rv2_verify_partial_f1.out`); a band of |z| between two of the sample's estimated w arguments (2.745 to
  3.027, 96 of 400 particles by the estimate, none of the sample) is caught: "a narrowed data path ... input y, output
  py, |log2(ratio) - 140| = 0.00039" (a sampled particle's actual argument, which the virtual drift and the strong
  beam's optics move off the estimate, falls in it), and an arm defect of 1e-11 confined to that band does not reach X
  at all (11.84 ulps, as genuine) (`out/rv2_verify_band_f1.out`). No witness of a miss on F1's tree was built.
- Reproduction: `probes/rv2_verify_partial.jl` (modes `first16`, `spread`, `band`; `out/rv2_verify_partial_base.out` was made
  by its first revision, the `first16` mode), `probes/run_logged_tree.sh` for the
  exported tree.
- Direction: none needed for this session; the note's text on the verification could say which particles it covers
  (F1's sample: 16 kept particles spread by index), so a later beam not spread in its index (a random or sorted beam)
  re-reads the coverage.

### RV2-11 (Note, F4, measured on `main` `c9e3313` = `9c6fba8` plus evidence): one row off its pin hides every judgement of its rounding file

- Brief: item 5, "any testset that a red earlier unit would hide". Code: F4's check at the end of
  `_rounding_instances` (`src/contracts/rounding_reader.jl:1345`, `error(... does not hold its pinned turns ...)`)
  and the suite's cache, `rounding_suite_instances(T) = get!(() -> ... _rounding_instances(T) ..., ...)`
  (`test/suite/common.jl:369`), which every testset of the two rounding files reads first; the judge's own rule is
  "one instance that throws is red by name; the set goes on" (`common.jl:388`).
- Claim: a row whose survival moves one pass makes the set's build throw, so every testset of the file errors at its
  first line and no row is judged: the moved row is named, the other rows' verdicts (G, X, the untouched check, the
  declarations' witnesses, the routes) are not read at all, and the throw repeats in each testset (the `get!` stores
  nothing). Loud, never a false green; the cost is diagnostic: a second, independent red elsewhere in the file stays
  unseen until the pin is fixed and the file re-run (20 minutes per precision on the integrated tree).
- Reproduction: F4's own synthetic defect planted by a prelude (`probes/rv2_pin_hides_prelude.jl`: the Float32 order-4
  quadrupole's compiled type survives one pass), the six column-0 testsets of `rounding_float32.jl` run by
  `test/run_extracted_testsets.jl` (`out/rv2_pin_hides_f32.out`): 6 of 6 blocks failed, each with 1 error, the
  `_rounding_instances` refusal; the judge 0 rows read (2 min, the build); the other five 0 to 6 passes before their
  first read of the set. The refusal names seven rows, not one: the method F4's probe adds covers a compiled type the
  six lattice cells' quadrupoles share ("lattice cell FODO" ... "TBA+sext" pinned at 3, derived 1, besides the long
  quadrupole's 2 -> 1); F4's probe built the long quadrupole's row alone and saw one (its report's "for the long
  straight quadrupole's compiled type alone" is the probe's intent, not its reach). The message lists every moved row,
  which is what a reader needs.
- Direction: keep the refusal for the validation scripts, and in the suite build the set with the pins reported rather
  than thrown (the turns testset red by name per moved row, the row judged at its pinned turns or skipped loudly), so
  one moved pin costs one red, not the file.

## Checked and found sound (U3)

- **The 256-bit w on its own switches and on the Float64 function's zone edges** (`probes/rv2_wbig_switches.jl`,
  `out/rv2_wbig_switches.out`): 256 against 512 bits where the two precisions take different forms (14.08 <= |z| < 19.4,
  the asymptotic series at 256 and not at 512), across y |z| = 30, at x near 6, 8 and 28 with small y, and at x + y near
  2e4 and 2e8: at most 0.96 x 2^-256 relative, 680 points.
- **The Float64 function at its zone edges and in its far field** (`out/rv2_w_accuracy_base.out`, (1)), on grids U3 did
  not use (log-spaced heights 1e-14 to 2): x in [5.9, 6.1] 3.17 eps (24321 points); x in [7.9, 8.1] 2.79; x in [27.5,
  28.5] 1.43; y in [6.9, 7.1] 3.20; x in (8, 28] with y in [1e-12, 1e-8] 2.01; x + y within 1e-9 to 10 % of 2e4 and of
  2e8, 61 splits each, 2.03 and 1.85; |z| from 1e-300 to 1 on 31 angles 4.23. The re-zoning and the shortcuts' moves
  hold (RV2-1 is the fraction's body, not its edges).
- **The Float32 function** (Float64 evaluation, rounded): at most 0.49 eps of Float32 on every zone above and 0.48 on
  the beam's arguments; its kick within 6.5 eps of the largest |K| at every eta from 0.01 to 0.999 (series, blend and
  elliptic routes).
- **The Float32 strong-beam rows, the baseline for F6** (`probes/rv2_f32_strong_rows.jl`, `out/rv2_f32_strong_rows_base.out`;
  N = 2000, every turn up to the row's, CPU and CUDA arms): all 30 rows verified with 0 violations; the worst px / py
  of either arm 15.35 ulps (near round, eta 0.05; 11.39 at 0.1, 9.39 at 0.2, the composed line 20.51), every other
  row 1.9 to 7.1; X's bound is at least C_A = 64, so the worst ratio is at most 0.24 (U3's 0.22 at eta 0.05).
- **The near-round validation script** passes on this tree with U3's numbers to the digit (40.532058875113385,
  2.945426005400283, the Float64 force 8.157838662928076e-12; CUDA parity Float32 2.67e-6, Float64 8.29e-13).
- **The callers** (`grep -rn faddeeva src ext`): the host kick (`faddeeva_w`), the device kick
  (`faddeeva_w_upper_reim`), the strong-strong Gaussian solvers through `gaussian_beambeam_kick` and
  `_gaussian_beambeam_kick_response` (host, `src/tasks/strongstrong/gaussian_pic.jl:1012-1019`) and their CUDA twins
  (`gaussian_pic_cuda.jl:872-1294`), the BigFloat reference (`faddeeva_w(::Complex{BigFloat})`, never the Float64
  function), the rule. No caller hands `faddeeva_w_upper_reim` a lower-half-plane argument (the kicks take |x|, |y|).
- **What the near-round declaration measures**: see RV2-5.
- **Device IR, both precisions** (`probes/rv2_device_ir.jl`, `out/rv2_device_ir_base.out`; standalone kernels compiled
  under `CUDA.@device_code_llvm dump_module=true`): `faddeeva_w_upper_reim`, `faddeeva_w_approx_reim`, the device kick
  and the device response compile with no dynamic call in Float32 and Float64 and run finite on every route (series,
  blend, elliptic; the fraction, its shortcuts and Weideman's form); the Float32 kernels carry 105 (w) to 420 (kick)
  double operations and 2 to 8 `fpext` to double: U3's Float64 evaluation, the baseline F6's Float32 function is to
  bring to 0. Device against host on 11 points of every form: Float32 equal to 1e-9 ulps, Float64 1.51 ulps of |w| (the
  two arithmetics; G's bound covers it).

## Checked and found sound (U5)

- **The Forest-Ruth helper's sites**: every order-4 branch calls `_forest_ruth_coefficients` (the generic body,
  `lattice_magnets.jl:2002`; the drift-kick design `_dk_design`, :2104; the exact bend's step designs
  `_bend_body_design`, :2196; the drift-kick body, :2531; the PTC finite-length cavities, `ptc_finite_length.jl:639`);
  the solenoid's multipole splitting is Strang only (`solenoid.jl:402-414`); no other order-4 composition in src/ or
  ext/ (grep for the constants, `cbrt`, `Yoshida`, `ORDER == 4`, `integrator_order`). The set's exactness (d2 = 1/2 - d1
  by Sterbenz, k2 = 1 - 2 k1 by the operands' exponents) holds in every binary type with p >= 2 by the docstring's
  argument; the suite's testset holds it in Float16, Float32, Float64 and BigFloat at 256 and 1024 bits (not re-run
  here). A dual's and a complex step's set is its value's (the testset).
- **U5's numbers reproduced** (`out/rv2_fr_steps.out`, (b)): case L, 8 cells, order 4, Float32, need k at 1 / 3 / 10 /
  20 turns 2.99 / 3.96 / 3.03 / 4.07 on the tree and 3.64 / 8.12 / 6.58 / 20.01 with the old set (`@eval`), U5's
  after and base to the digit.
- **The improvement is not case L's power-of-two step alone**: with the quadrupoles at L = 0.37 (k1 L kept) the tree
  reads 3.00 / 4.50 / 5.12 / 3.64 (nst 4: 3.28 / 4.60 / 3.27 / 4.40) against the old set's 3.34 / 11.29 / 13.30 /
  17.26, red (4 violations; nst 4: 16.53 at 20 turns). At L = 0.2 the tree reads 3.08 / 6.40 / 8.89 / 7.87 against the
  old set's 2.68 / 7.80 / 10.08 / 8.70, a growth that is not the coefficients': the reference integrating the arm's own
  Float32 set (U5's "T-rounded set", `@eval` of the BigFloat helper) reads the same, 3.04 / 6.26 / 8.66 / 7.65 (nst 4:
  8.22 at 10 turns against the tree's 8.23) (`out/rv2_fr_steps.out`, `out/rv2_fr_steps_lq02.out`,
  `out/rv2_fr_refset.out`): that lattice (k1 0.9 over 0.2 m) has a residual of its own, outside U5's question.
- **The applied steps** (`out/rv2_fr_steps.out`, (a)): the kernels apply `c * hstep` rounded in T, so a step's drifts
  and kicks do not sum to hstep exactly (Float32, 20000 random steps in [0.01, 5]: the drift sum off on 14778, at most
  0.675 eps, mean -0.0019 eps; the kick sum off on 12095, at most 1.351 eps, mean -0.0053 eps; the old set: means -0.504
  and -1.003 eps, the systematic bias U5 removed). Forming the applied steps consistently (`d2 = hstep / 2 - d1`,
  `k2 = hstep - 2 k1`, `@eval` of the order-4 branches and the exact bend's step designs) changes nothing systematic:
  case L at L = 0.2, need at 10 turns 8.89 (tree) against 11.02 (consistent steps), at 20 turns 7.87 against 8.54
  (`out/rv2_fr_steps_lq02.out`); single order-4 bends and a quadrupole at L 1 nst 3 / 4 and L 1.3 nst 3, both
  precisions, within 0.6 to 1.4 times the tree's readings either way (`out/rv2_fr_bends.out`; the drift-kick bodies read
  identically in both runs, so that `@eval` may not have reached their branch: unverified).
- **The drift-kick design's set** (the brief: "a design memoized with one set and a kernel using another?"): yes, by
  U5's measured decision and documented in `_dk_design`'s docstring: a Float32 element's design walks the formation
  type's set (BigFloat, d1 = `_FR_D1` widened) while its kernel walks the Float32 set; the exact bend's step designs
  instead take the kernel's own T step lengths (`_bend_body_design`), as its closed-form map requires. The memo's key
  `(T, f, args)` needs no set (the set is a function of the formation type, which is a function of T); the 256-bit
  reference's own design and kernel walk one set.
- **The misaligned identity**: `_misaligned_identity` (`misalignment.jl:532`) is reached from `compile_runtime`'s one
  wrap chain (`Knowledge.jl:3401`, ref_tilt outside the misalignment outside the turn modulation) and from the beam
  line's (`beam_line.jl:1347`, a `CompositeLine`, which declares nothing); the convention is judged before it; only
  `Marker` declares `_tracks_as_identity` and only the `:marker` kind compiles to it (`thin_elements.jl:323`, method
  `Symplectic6DMap` only). Every code path that special-cases a `MisalignedElement` (the host plan, the CUDA
  preflight and elementwise route, `track_luminous`, the strong-beam descent, the aperture's context, the arc length,
  the reference ramp's rebinding) handles the bare marker as any op; nothing records in an element's own frame
  (the BPM's offset is `BPMObserver`'s); the MAD-X translator has no EALIGN and refuses a marker with length; the
  parameter-effectiveness contract carries a reason for each of the marker's seven placement parameters and its type
  (`Contracts.jl:5452-5554`); `ref_tilt` keeps its `RefTilted` wrap (already ledgered, small observations of the second
  session, item (1)); U5's testset holds the CPU and CUDA bitwise identity, the TOML round trip, the knob recompile,
  the dual and BigFloat forms and `one_turn_matrix` (read, not re-run); on the task routes it does not take (it tracks
  the bare op), a `TrackingTask` over a quadrupole, a marker misaligned in all six parameters, a drift, a quadrupole and
  a drift, 2000 particles, 3 turns, the fused CPU plan and the fused CUDA launch, both precisions, both conventions,
  returns every coordinate bit for bit the aligned line's (`probes/rv2_misaligned_line.jl`,
  `out/rv2_misaligned_line.out`). A user sees the parameters on the spec and in every record, and the construction help
  says the misalignment compiles to the bare marker; the identity is exact, so nothing needs to be loud.

## Part 2: the fix units (reviewed on their commits as they appear, before integration where so marked)

### F3 (`1e7495d` the widening, `37d19bc` MPFR's caches; read on F3's branch, before integration)

- **RV-6, the widening reaches SpectralNoise tables and knob expressions**: the first pass's own probe re-run on F3's
  tree exported (`probes/rv2_widen.jl`, a copy of `RV/probes/rv_widen.jl` with the tree read from the environment;
  `out/rv2_widen_f3.out`) against RV's base output: the set's 270 Float32 spec instances 0 float leaves off Float32
  (as before); the crab cavity's two SpectralNoise tables 64 + 64 entries off the arm's widened entry -> 0 and 0, the
  RF cavity's 64 -> 0, the knob quadrupole's compiled reference 1 leaf off its literal twin's (3.97e-8) -> 0, every
  reference verified with 0 violations in both precisions (CPU distances 2.07 / 2.08, 3.4 / 5.01, 2.48 / 2.16 ulps).
  The SpectralNoise rule's sigma, band and lb stay Float64 leaves of the reference's spec: by F3's decision (the arm's
  compile reads them in Float64 whatever T; `_widening_kept_fields` declares them), which the suite's spec tripwire
  exempts by declaration. A knob expression is resolved at the reference's build with the knob values then in force
  (documented in `_widen_through`'s docstring): a reference built at another moment than its arm, with a knob moved
  between, would differ; the reader builds both in one call.
- **RV-10, MPFR's caches**: read. The warm at load (3.4 ms, 4096 bits) guards a formation that reads MPFR's constants;
  F3 measured that none does today (every cache at 0 bits after 194 formations on the base), so the change is a guard,
  as its docstring says; its test reads the four caches in a fresh process.
- **F3's branch rebased on `f2d2539` (tip `a665205`, before integration), read again.** The widening probe re-run on
  the tip's export (`out/rv2_widen_f3tip.out`): every line equal to `out/rv2_widen_f3.out` (the two SpectralNoise
  tables and the knob reference 0 leaves off, every reference verified). Its later commits read: `dd153f5`
  (`resolve_knobs` evaluates each knob parameter once again, the receipt and the flag rule's input one evaluation:
  the loop's `r` passed as `resolved=`; correct by reading); `8675d84` and `a665205` (the backend script accepts only
  the declared-member NOT JUDGED, the phrase checked against the reader's source read relative to the script): the
  phrase is still `_rounding_g`'s on F1's tip (`503f993`, `rounding_reader.jl:153`), so the two units agree; the
  check reads the phrase anywhere in the file, not in `_rounding_g` itself, a narrow tripwire of RV2-4's kind.
- **Landed on `main` as `1ef3091e`..`869b036d` (evidence `287bcf6a`, report `e50a223a`).** `git range-diff` of the
  tip RV2 read (`a665205`, on `f2d2539`) against the rebase the coordinator landed (`04d766f`, on `4fde59f`): all five
  patches equal, so the readings above stand; the integrated tree's rounding files (below) carry them. F3's own
  remaining items (its report): the phrase copied, not derived from `_rounding_line_member_reason` (the narrow spot
  above); `turn_modulation.jl`, `contracts_metadata.jl` and `lattice_machine.jl` not run on its last tree.

### F4 (`2fe320c` turns pinned, `79be284` stream ids, `90c7709` the kick fingerprint; read on F4's branch)

- Read: the turns table (14 rows, the same in both precisions; a derived value off its pin throws at the build, the
  survival check scoped through `_ROUNDING_SURVIVAL` for the test), the stream-id table (six fixed ids in a band
  "round" in ASCII, claimed per class; a second claim by another class warns through `claim_rng_id!`, it does not
  refuse), the fingerprint accounting (every one of the ten moved BR lines reproduced bitwise with the host's old w put
  back: U3's alone). No probe of mine yet; re-read on the integrated tree.
- **Landed on `main` as `fbcf4e4`, `11374c9`, `2aa53f5`, `8b6807e` (report `9c6fba8`); read there.** The pins against
  F2's set before integration (`probes/rv2_f2_f4_turns.jl` on F2's `2818aee` exported, F4's table copied from `fbcf4e4`;
  `out/rv2_f2_f4_turns.out`): F2's set holds 284 rows per precision (274 + F2's ten), 14 of them below 3 turns in each
  precision, every one at F4's pin; no row off its pin, no pinned label and no stream-id label missing. F2's rows draw
  nothing (no noise rule, no radiation; grep of its diff), so the stream-id table needs no new entry, and F4's
  "every row built alone equals the whole set's" testset iterates the set, not a count of 274 (`test/suite/common.jl`,
  `rounding_suite_labels`; the 274 appears in comments only). `git merge-tree` of F2's commit onto `main` `9c6fba8`
  lists no conflict; F2's rebased `1782a0b` equals `2818aee` by `git range-diff` save F4's lines in context.
- The stream ids: `claim_rng_id!` records the id under the registry's lock and stays silent for the same class (the
  reproducibility handle), so the Float64 and Float32 builds and a rebuild claim each id once; the two `:turn_rule` rows
  hold distinct ids; a sharing warning would need another explicit claim of an id in the "round" band (none in `src/`
  or `test/`, grep) or the automatic counter to reach 8.2e18. Sound.
- The survival hook: `_ROUNDING_SURVIVAL` feeds `_rounding_survival_turns` only; the declarations' gate
  (`_lattice_survives_declared`, `src/elements/lattice_magnets.jl:2672`) and the survival-edge row's bisection
  (`survival_edge_k1`, `src/contracts/rounding_reader.jl:952`) call `_lattice_survives` directly, at 3 turns. For F4's
  test this is harmless (it reads turns only); the two consumers reading survival at different turn counts is RV2-10.

### F1 (`c635477` the verification, `8430c47` the scale over survivors; read on F1's branch)

- **F1's branch rebased on `f2d2539` (tip `503f993`, before integration), read again.** RV2-8 is resolved there: the
  walk reads `_declared_for(_declared_class(op), T)`, X's `db` and `_rounding_g`'s `db` the three-argument,
  per-coordinate bounds (`rounding_reader.jl:121, :650, :842` on `503f993`); the reader's own G line is gone (G lives
  in `_rounding_g`). The central-difference nudge (`976fe8a`, F1's `f9a2fee` rebased): the branch-narrowed witness of
  RV2-6 re-run on the tip's export (`probes/rv2_verify_partial.jl 400 spread|band`, `out/rv2_verify_spread_f1tip.out`,
  `out/rv2_verify_band_f1tip.out`) reads as on `c635477`: the band witness (96 of 400 particles on the branch, none of
  the sample's) refused as "a narrowed data path"; the spread mode's branch reached by no particle, so nothing to
  catch. Landed on `main` as `9ceb52a`..`c403476` with `2f63865` (a test comment) and `dc48685` (its suite runs): the
  three lines as on the tip (RV2-8 resolved on `main`).
- F1's tests on the tip, read for vacuity (brief item 5): the red-witness testset's (12) and (13) reach every branch
  that suppresses a judgement with synthetic arms (they run without a GPU), each asserting its named sentence and
  that nothing else is suppressed: not vacuous. Two narrow spots, neither a lead: (13)'s source tripwire, that the
  suite's judge and the triage call `O._rounding_verdict(` and "hold no rule of their own", tests for the old copies'
  spellings (`dying = `, `rd.verified ||`), so a third copy spelled otherwise passes it (RV2-4's pattern); and the
  routes tripwire's per-method loop now keeps only `_no_exact_route` methods on Octopus's own types
  (`parentmodule(...) === Octopus`): it iterates no method today (no Octopus kind declares a reason), as on the base,
  and a declaring method on a type an extension module defines would be left out without a word.
- **RV-2, the per-coordinate nudge**: RV2-6 above (the spread sample reaches the beam's extent; the band witness is
  caught). The check's response test needs the narrowed term's share of the response above about 2^-20 (7e-7) to be
  seen; a narrowed term whose derivative share is below that changes the value by less as well (F1's three uncaught
  `_ps_or_dead` rows read as genuine).
- **RV-5, the scale over the survivors**: read: each particle's peak |c| written by the worker task that owns it, folded
  over the particles the reference keeps at the judged turn; the task-managed branch folds each kept particle's input
  and output; an empty survivor set gives a zero scale, which `_rounding_distance` handles (its constants testset).
- **RV-17, one G** (`50a0be3`, read): the reader calls `_rounding_g` at each judged turn with its scale and its member
  series; the member rule, the NOT JUDGED texts and the loss rule live once. Its line-member phrase ("the line holds a
  member whose declared class bounds CPU against CUDA in <T>") still contains F3's accepted phrase
  (`validation/tracking_backend_consistency.jl`, `_ACCEPTED_NOT_JUDGED`, checked against the reader's source at the
  script's start, `f7f306f`): the two units' changes agree. A particle lost on one backend only is now red where it
  was NOT JUDGED (no particle finite on both arms; a line holding a CPU-CUDA member): an acceptance change F1 lists the
  probing tests for.

### F5 (`84ed696`, the warning's loss at 0.1 m; read on F5's branch)

- Read: `_DK_SURVIVAL_LOSS = 0.1`, `_dk_survival_lost` for both models, the message and the docstring's single-magnet
  limit naming the open row; adopted by the owner's rule with the truth at the same 0.1 m (off-axis survivals 212 -> 0,
  silent losses 431 -> 14, none added, false alarms 0 -> 0), and reported against the 1 m truth (168 losses silent there,
  all off-axis twins; 520 of 5164 magnets kept within 1 m now warn). Blast radius as run: `only=elements_tracking`
  and `only=core` whole, the fingerprint, the triage's quick mode, the ESR and HSR compiles; not run: the rounding files
  (two of their rows, "drift-kick body, 0.5 rad per body step" and "... its design term beyond the 0.25 rad per step
  edge", now log the warning at build, which the suite's NullLogger hides) and `contracts_metadata.jl`, whose
  effectiveness contract perturbs `bend_model` to `:drift_kick` on example specs (no test there reads a warning; grep):
  the gate covers both.
- **F5's neighbour audit, measured on `main` `b576193` (F5 integrated)** (`probes/rv2_warn.jl`, the first pass's
  `rv_warn.jl` with parts (4) and (5) added, `out/rv2_warn_f5.out`; `probes/rv2_warn_rect.jl`, `out/rv2_warn_rect.out`):
  (1) every compile route warns once with its remedy (nst 3 for the 1.5 rad order-2 sector bend at nst 1): compile,
  memo hit, a TrackingTask, a `:line` spec, the Float32 build, the 256-bit reference's build, a knob recompile, a MAD-X
  translation; (2) the verdict memo under 8 concurrent tasks: 48 of 48 verdicts equal to the serial ones, 48 entries;
  (3) 384 fresh compiles of the first pass's grid: 139 warned (99 at 1 m), none without a remedy up to 64, median 550
  us (the slowest, 0.35 to 1.04 s, the first compiles of their types); 200 distinct warned magnets cold in 0.27 s;
  (4) the remedy where the rule moves it most: rectangular drift-kick bends (faces of half the angle) at order 2 name
  nst 13 to 62 on L 1 and 2 m from 0.6 to 1.7 rad (L 2 m, 1.5 rad: 62, fresh compile 8.6 to 9.0 ms, a repeat 36 to 40
  us, F5's numbers), their sector twins 2 to 4; order 4 names 5 to 12. On L 3 m the remedy passes the search's 64:
  1.3 to 1.7 rad warn with "no nst up to 64" (7 of 45 magnets on the finer grid; the message says so). The remedy falls
  again from 1.8 rad (9 to 16), where the `:exact` twin loses the probe itself by pass 6 to 11: not monotonic in the
  angle. In every one of these the drift-kick body takes the probe beyond 0.1 m at pass 1 while the twin keeps it 30
  passes. (5) The two instance-table rows that now warn ("drift-kick body, 0.5 rad per body step", turns 1; "drift-kick
  body under Forest-Ruth, its design term beyond the 0.25 rad per step edge", turns 3) log one warning each at the
  set's build in each precision, the Float32 row's text carrying the Float32 h (0.30000001192092896); their turns are
  the survival check's, unchanged. No lead: the warning stays loud where no nst helps; the size of the rectangular
  bends' remedy at order 2 is F5's own surprise, here bounded (a Note for the owner's later ring-level check).

### F2 (`2818aee`, the declarations; read on F2's branch before integration) and its integration with F1

- **RV2-8 (Minor, for the integration of F1 and F2): the per-coordinate bound must reach G in F1's `_rounding_g`.**
  F2 (RV-13) bounds each coordinate by the causes that name it (`_declared_exact(d, T, c)`, `_declared_cpu_cuda(d, T,
  c)`) and edits four lines of the reader's judging half on the base: the walk (`_declared_for`), X's `db` line, the
  reader's own G `db` line and `_rounding_g`'s `db` line. F1's `50a0be3` (RV-17) removed the reader's G into
  `_rounding_g`, which on F1's branch still reads the two-argument summary bound,
  `db = (declared !== nothing && c in declared.coordinates) ? _declared_cpu_cuda(declared, T) : nothing`
  (`50a0be3:src/contracts/rounding_reader.jl:770`), as does X's line at :613 (`_declared_exact(declared, T)`) and the
  walk at :121 (`_declared_class(op)`, not `_declared_for`). F2's merge testset (`rounding_float64.jl`, "A merged
  declaration bounds each coordinate ...") checks the per-coordinate bound through the reader's X notes only (the faced
  bend's y within 4096); no test reads G's bound per coordinate, so a resolution that keeps `_rounding_g`'s two-argument
  call passes every test while G bounds a coordinate by a cause that does not name it (RV-13 back, on G alone).
  Direction for the cherry-pick: after integrating both, `grep -n '_declared_cpu_cuda(declared, T)\|_declared_exact(declared, T)\|= _declared_class(op)$' src/contracts/rounding_reader.jl`
  returns nothing in the judging paths, and the merge testset gains a G line (a merged declaration with different
  CPU-CUDA bounds per coordinate, `_rounding_g` on synthetic arms reading the smaller one).

- **RV2-9 (Major, F2): five narrowed guards leave a B undeclared just outside their new edges, four on magnets F2's
  scans did not use, the many-steps one on F2's own magnet** (the skew and many-steps instances added after the first
  commit of this lead). Note: section 4.1 ("its guard reads the kernel's own quantity"); F2's brief item 2 ("move the edge to
  [the B's onset]; where the onset cannot be separated from A (a B that comes and goes with the parameters), keep the
  edge and state the factor"); `docs/experiences.md`, "A B lives in a parameter range, not in a branch". Code: F2's
  `2818aee`, the pitched frame's guard (a pitch sine above 1e-4, `src/elements/misalignment.jl`), the translation's
  (above 0.5 mm), the near-round strong beam's (eta below 0.08, `src/elements/strong_beam.jl`). Claim: read by the
  rounding reader on the CPU arm (N = 2000, 3 turns), on F2's tree exported and on `main` `b576193` (the base with F5,
  which touches no declaration) (`probes/rv2_guard_edges.jl`; `out/rv2_guard_edges_f2.out`, `out/rv2_guard_edges_base.out`):

  | instance (just outside F2's edge) | base: declared, reading | F2: declared, verdict |
  |---|---|---|
  | quadrupole L 3 k1 0.5, x and y pitch 0.7e-4 (sine 0.99e-4), Float64 | yes, 551 ulps (z, t3), within 8192 | no: RED, z 186 / 368 / 551 ulps at t1 / t2 / t3 against C_A max(envX, 1) = 64 / 64 / 66.3 |
  | sextupole L 2 k2 6, x_pitch 5e-5, Float64 | yes, 173 ulps (z) | no: RED, z 116 / 173 against 64 |
  | near round eta 0.085, Float64 | yes, 90.5 ulps (py) | no: RED, py 90.5 against 80.2 (envX 1.25) |
  | octupole L 0.5 k3 300, offset 0.45 mm in x and y, Float32 | yes, 77.6 ulps (y) | no: RED, y 77.6 against 76.0 (envX 1.19) |
  | drift-kick body L 1, angle 0.3, k1s 0.025 (skew content under F2's 0.03), nst 3, order 4, Float64 / Float32 | yes, 79.1 / 86.1 ulps (py, t2) | no: RED, py 79.1 / 86.1 against 67.6 (envX 1.06) |

  At the suite's N = 400 on `main` with F2 integrated (`probes/rv2_guard_edges_n.jl`, `out/rv2_guard_edges_main_n400.out`):
  the 3 m quadrupole 8.33 of C_A max(envX, 1) (z 550 ulps), the 2 m sextupole 2.69, eta 0.085 1.04, the skew body 1.24
  / 1.14 (Float64 / Float32), all red; the Float32 octupole at 0.45 mm 0.78, green at that N (red at 2000).
  The other 24 readings of the probe (both precisions) are green on both trees; F2's scans measured the pitched frame's
  onset on two sextupoles (L 0.25 and 1) and a quadrupole (L 0.4) only, where 1e-4 reads A at 0.78 to 0.80 and 2e-4 B
  (`result/simplification_batch_s3_2026_12_12/F2/base/scan_all_Float64_n2000.out`). The pitched B is not monotonic in
  the pitch: the same 2 m sextupole reads B (173) at 5e-5 and A (39) at 9.9e-5, so no pitch threshold separates it;
  it grows with the length (the 3 m quadrupole's 551 at a sine of 0.99e-4). The near-round onset lies above 0.085
  (0.07 read 0.976 of the bound in F2's scan; 0.09 reads 78.9 ulps, green with envX above 1.23). Every set row stays
  green on F2's tree (F2's report): these instances are outside the set, and a later row or a triage instance there
  reads red.
- Direction: for the pitched frame and the translation, keep the base's edges (any pitch up to 1e-2; translations above
  0.1 mm) and state the factor in the `why`, as the brief's alternative says, or find a guard quantity that scales with
  the B (the length and the strength enter); for the near round, move the edge to where the scan's ratio falls clearly
  below 1 (0.1 read 0.78) and re-read 0.085 to 0.1 on both arms at N = 2000; for the skew content, the same choice as
  the pitch (the base's "any skew content" with its factor, or a quantity carrying the body's length and angle); for
  the many steps in Float64, the base's 32 (the fractions above read at most 0.81 at nst 40 but for the 3 m body's
  1.05, so the base's own edge wants a long body at nst 32 read too); add a
  row just outside each kept edge on a long magnet (the 3 m quadrupole) so the set sees the next narrowing.
- The other moved guards, read the same way (`probes/rv2_guard_edges2.jl`; `out/rv2_guard_edges2_f2.out` on F2's tree,
  `out/rv2_guard_edges2_base.out` on `main` (started on `b576193`, the worktree rebased onto `9c6fba8` while it ran;
  neither touches a declaration)): the skew edge's instance in the table above (the row added there, red in both
  precisions; a second skew body, L 2, angle 0.5, k1s 0.02 with k1 1, nst 4, reads 21.9 / 23.2 ulps, green: the skew B
  depends on the magnet as the pitched one does); the many-steps edge (64 in Float64, 24 in Float32): undeclared on F2
  and green on drift-kick bodies of nst 56 (order 2, 56.0 ulps) and 60 (k2 5, order 4, 65.4 ulps at t2, near its 67.6)
  in Float64 and nst 22 in Float32 (51.2), but red at other step counts (the next item); the `:exact` sbend at nst 48 / 60 (Float64) and 20 (Float32) is red on both
  trees, undeclared on both by the survival gate (RV2-10; at nst 60 and nst 20 only at t3, beyond its 2 surviving
  turns); the solenoid's band (within 0.1 rad of pi): 3.0 and 3.27 rad per step, with and without a normal
  quadrupole, undeclared on F2, every reading at most 65.5 ulps, green in both precisions; the patch's 1 mm edge: four
  patches at 0.9 mm, undeclared on F2, at most 28.7 ulps, green. Every reading other than those named is equal on the
  two trees (the declarations change verdicts, not the tracking).
- **The many-steps edge (64 in Float64) lies above the B on F2's own magnet** (the fifth guard, added after the lead's
  second commit; `probes/rv2_many_steps.jl` and `probes/rv2_many_steps_fine.jl`, `out/rv2_many_steps_f2.out` and
  `out/rv2_many_steps_fine_f2.out`, F2's tree, CPU arm, N = 2000, 3 turns, every magnet surviving 3 turns, each
  reading the largest over the turns and coordinates of d / (C_A(t) max(envX, 1))). F2 scanned its row "dk body h 0.1
  K0 h" (a 1 m drift-kick body of 0.1 rad, order 4) at nst 8, 16, 24, 32, 40, 48 and 64 and put the edge at its first
  B, 64 (`result/simplification_batch_s3_2026_12_12/F2/base/scan_all_Float64_n2000.out`). Between its last two scan
  points the same magnet reads B, undeclared and red, at 5 of 7 step counts:

  | nst (F2's own magnet, Float64) | 48 | 50 | 52 | 54 | 56 | 58 | 60 | 62 |
  |---|---|---|---|---|---|---|---|---|
  | fraction of the bound | 0.95 | 1.20 | 1.41 | 0.93 | 1.80 | 1.39 | 1.19 | 0.89 |

  At the suite's N = 400, on `main` with F2 integrated (`out/rv2_many_steps_fine_main_n400.out`, the probe's N an
  argument): 1.15 / 1.34 / 0.88 / 1.60 / 1.20 / 1.42 / 1.06 at nst 50 to 62, six of seven red.
  (nst 56 at N = 2000: six violations, px 151 ulps against 84.2 at t3.) Stronger and longer bodies read B from nst 48, one from 40
  (fractions at nst 40 / 48 / 56): L 2, 0.2 rad, k2 5: 0.73 / 1.19 / 1.58; k2 10: 0.80 / 1.12 / 1.65; L 2, 0.4 rad,
  k1 0.5: 0.81 / 1.23 / 1.54; L 3, 0.3 rad, k1 0.2: 1.05 / 1.52 / 0.91. Each is declared from nst 32 (bound 4096) and
  green on the base. The B is not monotonic in the step count (A at 54 and 62 between B's; the k2 5 body read A at nst
  60 in `rv2_guard_edges2`, 0.97), which is the brief's case for keeping the edge and stating the factor. The Float32
  edge (24) holds on the instances tried: nst 16 and 20 read 0.55 to 0.85 on the same five bodies.
- F2's declared-bounds tripwire (`rounding_suite_declared_bounds`, `test/suite/common.jl` on `1782a0b`) reads only the
  set's declared instances (one op, its declaration read), so a cause reached only as a member of a longer line would
  be skipped without a word. Static check on F2's tree (`probes/rv2_bounds_coverage.jl`, `out/rv2_bounds_coverage_f2.out`):
  every one of the ten causes declared on some op of the set, in each precision, has at least one declared instance
  (1 to 16), so the tripwire reads every cause's bound today. It checks one side (the stated bound at most twice the
  rule from the suite's own reading); a bound below the reading is the judge's red. Sound; no coverage tripwire states
  "every cause has a declared instance", which this probe is.

### F2 landed (`1782a0b`, `a0fca9f`, `3997243`, report `f2d2539`): its findings (1) to (3) checked independently

Read on `main` with F2 integrated (this branch rebased onto `f2d2539`); F2's own probe for the reproduction
(`F2/probes/f2_read.jl <T> 2000 scan:<name>`, cut to each finding's instances by `probes/rv2_f2_findings.sh`;
`out/rv2_f2_findings_{quarter,solenoid,pitch}_{Float64,Float32}.out`), RV2's probes for the rest. F2's rebased commit
equals the one RV2-9 read (`git range-diff`), so RV2-9 to RV2-11 stand on `main`.

- **(1) The quarter turn's bound exceeded inside its guard: confirmed, and a band, not a point or a pole.** Reproduced
  at N = 2000: the stepped body (L 1, h = b0 = 4a, k1 0.1, nst 2, order 2) at a = 1.5705 rad per body step reads px
  2.69e5 / 3.58e5 ulps at t3 (Float64 / Float32) against 65536 / 32768, CPU against CUDA 1.81e5 / 1.85e5 against
  32768. Across the step angle (`probes/rv2_quarter_pole.jl`, `out/rv2_quarter_pole.out`; Float64, CPU arm, N 400, one
  turn): 94 ulps at 1.56, 1844 at 1.570, then 9.2e4 to 1.7e5 (1.4 to 2.6 times 65536) at every angle tried from 1.5704
  to 1.572 (pi/2 itself 1.09e5), back to 6.5e4 (0.99) at 1.58. (pi/2 - a) times the reading is not constant: a band
  about +-1.2e-3 rad wide where the kernel leaves its cancellation-free form (the jump 1844 -> 9.2e4 between 1.5700 and
  1.5704), not a 1/(pi/2 - a) pole, so a finite bound would hold (by the census's rule about 2^21 from these
  readings), or the band can be refused. The plain bend (no kick, one step) reads 2.8e3 to 4.8e3 in the same band,
  within the bound. The band needs a quarter turn per body step: a total angle of pi at nst 1, order 2 (F2's
  instance turns 2 pi in 1 m), so it is far from a usual magnet: Minor in RV2's reading.
- **(2) The solenoid's bound exceeded inside its band: confirmed.** `SolenoidSpec(L=0.8, kn=(0, 0.2), nst=2)` at 3.14
  rad per step reads px 1228 (Float64) and px 1426, py 1029 (Float32) against 1024 at N = 2000 (F2 read 1572 / 2685,
  its draw): the band's bound came from the set's solenoids without a multipole. At 3.0 rad per step (outside F2's
  band, inside the base's ">= 3.0") the Float32 instance reads B undeclared on x, y, py (1.20, 1.00, 1.06 of
  C_A max(envX, 1)): x was not a coordinate of the base's cause either, so x is pre-existing, y and py are F2's
  narrowing (RV2-9's class). At 2.0 rad per step the same Float32 solenoid reads y 1.05, undeclared on both trees
  (pre-existing, outside every guard).
- **(3) G inside the pitched frame: reproduced only at N = 400 in Float64, and explained: envT samples a quantized
  coordinate.** RV2-12 below.

### RV2-12 (Minor, F1's G with F2's declarations; measured on `main` `f2d2539`): G's envT misses a coordinate quantized by a large intermediate, so its verdict turns on the members' seeds

- Note: section 1, item 2 (G: CPU against CUDA within 32 max(envT, 1), envT the CPU's own response to inputs moved
  one ulp, `_ROUNDING_MEMBERS` = 8 runs); F2's report, finding (3). Code: `src/contracts/rounding_reader.jl:72`
  (`_rounding_member`: every input moved one ulp of its own value, a seeded random direction), :416-:476 (envT the
  largest distance of the eight runs from the CPU arm, per coordinate, per turn, run when G needs it).
- Claim: where an element passes a coordinate through an intermediate much larger than the coordinate's scale, the
  output is quantized at the intermediate's ulp, and a one-ulp move of the inputs crosses a quantum only by chance;
  envT then reads 0 or a whole quantum, and G's bound jumps by the quantum's factor with it. The pitched sextupole
  (L 0.25, k2 6, nst 2, x_pitch 10 mrad): px goes through the pitch (0.01) in the frame's transform (the cause's own
  why: "the exit face's O(sin pitch) momentum term cancels the entry's back out", `misalignment.jl:314`), and
  ulp(0.01) / ulp(px's scale 2e-5) = 2^9 = 512, the envT every reading below takes when it is not 0
  (`probes/rv2_pitch_g.jl`, `out/rv2_pitch_g.out`, both arms, CUDA active):

  | precision, N | px cc at t1 / t2 / t3 (ulps) | envT at t1 / t2 / t3 | G |
  |---|---|---|---|
  | Float64, 400 | 757 / 1254 / 1424 | 0 / 0 / 512 | RED at t1 and t2 (bound 32) |
  | Float64, 2000 | 767 / 1272 / 1785 | 512 / 512 / 1024 | green (bound 16384 to 32768) |
  | Float32, 400 | 757 / 1269 / 1781 | 512 / 1024 / 1536 | green |
  | Float32, 2000 | 767 / 1278 / 1790 | 512 / 1024 / 1536 | green |

  The CPU-CUDA difference is 1.5 to 3.5 quanta (757 to 1790 ulps) at every N and precision: the same physics, read red or green by whether one of the
  8 x N perturbed particles crossed a quantum. Pitches 3, 5, 7 mrad at N = 400 read envT 128 to 512 (their quanta)
  and green. The suite reads N = 400 with fixed member seeds, so a set row's G is deterministic but fragile: a new
  beam, N or seed can flip it. The same mechanism applies wherever a declaration states an exact bound and no
  CPU-against-CUDA bound because the element rounds at a larger intermediate: the translation (the displaced beam's
  scale) and the pitched frame on `main`. On the set itself (`probes/rv2_g_envt_rows.jl`, `out/rv2_g_envt_rows_main.out`;
  the 52 rows per precision whose label names a pitch, offset, misalignment, patch, roll or tilt, N = 400, both arms):
  11 rows per precision have G resting on envT somewhere (cc above 32 on a coordinate no declaration bounds), every
  envT there 16 or more and cc at most 0.125 of its bound: the set is green with margin today, and its only way to
  red is the one shown above, an envT that reads 0.
- Direction: let G read the quantum directly where it is the cause (envT with inputs moved by the intermediate's
  scale, or the declared cause stating its CPU-against-CUDA bound, as the quarter turn's does), rather than an
  estimator whose zero is a sampling event; at least, name envT 0 next to a cc of many ulps as suspect.

### F6 (the Float32 w(z) in Float32 arithmetic; previewed on F6's working tree, read on its commit `7cb584a`, landed as `61bf9e7`)

- Tree: a copy of F6's worktree taken at 13:28 (`df4f7f0` with F6's `src/math/SpecialMath.jl`, its only source change
  then), `/tmp/claude-octopus-sb3/RV2/f6snap`; the outputs' headers name it. F6's commit `7cb584a` (its branch, on
  `f2d2539`): its `src/math/SpecialMath.jl` byte-identical to the snapshot's (`diff`), so every reading below is the
  commit's; `docs/public_api.md` updated in the commit (the old sentence noted below is gone).
- Landed on `main` as `61bf9e7` (report `4fde59f`): its `src/math/SpecialMath.jl` differs from `7cb584a`'s by one
  docstring paragraph (the cost, a third timing run), no code. Re-read on `main`: the device IR
  (`out/rv2_device_ir_main_f6.out`) as on the snapshot (Float32 w and kick 0 double operations, the approx kernel's 2,
  Float64 unchanged at 105 / 275 / 1378 / 2444). The set's 30 Float32 strong-beam rows (`probes/rv2_f32_strong_rows.jl
  2000 Float32`, both arms, CUDA active, on the snapshot's tree, whose source is the commit's; `out/rv2_f32_strong_rows_f6.out`
  against `out/rv2_f32_strong_rows_base.out`): every verdict and every row's worst px / py identical to the Float64
  evaluation's (eta 0.05: 15.35 ulps on both), the largest X ratio 0.240 (eta 0.05), as F6 reports.
- Accuracy on RV2's own grids (`probes/rv2_w_accuracy.jl Float32`, `out/rv2_w_accuracy_f6snap.out`): every grid of
  part 1 at most 0.488 eps of Float32 (the zone edges, the near-axis fraction, the far field to 2e8, tiny |z|, 10000
  random points), the strong beam's z1, z2 at eta 0.01 to 0.999 at most 0.483, and the kick's error per component
  the same as the Float64 evaluation rounded (2.2 to 6.5 eps of scale at eta 0.01 to 0.1): a correctly rounded w gives
  the same values, as F6 claims. On points those grids lack (`probes/rv2_w32_edges.jl`, `out/rv2_w32_edges_f6snap.out`):
  the switch circle |z| = 6 (1 +- d) on 181 angles over the whole upper half plane 0.428; 10000 random points with
  x < 0 0.469 (their mirror the same); the huge-argument switch at 2^62 and up to floatmax 4.37 at worst, at floatmax
  on the diagonal (w subnormal, as F6 states for |z| 1e38).
- Device IR (`probes/rv2_device_ir.jl`, `out/rv2_device_ir_f6snap.out`, against `out/rv2_device_ir_base.out`): the
  Float32 `faddeeva_w_upper_reim` 0 double operations (105 and 2 fpext on the base), the Float32 device kick and its
  response 0 (420 and 8 on the base), no dynamic call, the device equal to the host on the probe's points. The Float32
  `faddeeva_w_approx_reim` kernel holds two: `fmul double %x, 0x3BF921FB54442D19` (pi 2^-64) and its `fptrunc`, twice,
  the large-argument reduction of the device's Float32 sin and cos in the reflection's `exp(-z^2)` below the real
  axis (`probes/rv2_w32_approx_ir.jl`, `out/rv2_w32_approx_ir_f6snap.out`); there the device differs from the host by
  up to 2 ulps of |w| (17 of 20 points bitwise), the two backends' exp, sin and cos. The kick never takes that branch
  (it takes absolute coordinates). F6's docstring says "no Float64 operation" of the Float32 algorithm, true of
  `faddeeva_w_upper_reim`; for `faddeeva_w_approx_reim` it is true on the host, not quite on the device.
- The near-round validation (`validation/near_round_gaussian_transition.jl`, the snapshot's copy, which adds a comment
  only; `out/near_round_transition_f6snap.out`): every output line equal to the base's (`out/near_round_transition_base.out`)
  but the precompile lines, the Float32 conditioning factor 2.945 and CUDA parity 2.67e-6 included, as F6 states.
- Below the real axis (`faddeeva_w(::Complex{Float32})`, the reflection): 9.26 eps at worst on 1071 points (x in
  [0, 5], -y in [1e-3, 3]; 235 above 0.5), against 0.488 for the Float64 method rounded on the same points; F6's
  docstring states it (36 eps on its 294 points). `docs/public_api.md:1965` still says a Float32 argument "is
  evaluated in Float64 and rounded (within 0.5 eps of Float32)" on the snapshot's tree; the commit rewrites it, the
  lower half plane's 36 eps stated.
- Edge values (`out/rv2_w32_edges_f6snap.out`, (e)), Float32 against the Float64 method rounded: `(Inf, Inf)` gives
  (0, 0) where the Float64 path gives (NaN, NaN), while the asymptotic branch's comment says "w's limit, 0 (as the
  Float64 path's shortcut gives)"; `(-Inf, 1)` the sign of a zero; on the real axis just inside |z| = 6 the Float32
  Weideman form's real part is -7.96e-11 where w's is 2.5e-16 (0.014 eps of |w|: within the claim, but of the wrong
  sign). It does not show in the kick: Ky on the axis y = 0 (zero in exact arithmetic, the two real parts cancelling)
  reads at most 6.6 / 4.7 / 3.3 / 2.8 / 2.0 eps of Float32 of the largest |Kx| at eta 0.05 / 0.1 / 0.2 / 0.5 / 0.9
  over x to 12 sigma, the same maxima on the snapshot and on `main` (nonzero at 798 of 4001 x on the snapshot, 3712
  on `main`): the cancellation near the core, pre-existing (`probes/rv2_ky_axis.jl`, `out/rv2_ky_axis_f6snap.out`,
  `out/rv2_ky_axis_base.out`).
- F6's testset (`test/suite/elements_tracking.jl`, "The Float32 Faddeeva function in Float32 arithmetic ..."): the
  constants against their 512-bit generator, the host IR, 1 eps on 791 points (the alternative's worst, the kick's
  arguments at eta 0.05 and 0.07, |z| = 6, a grid, the far field), infinite and NaN arguments, and with CUDA the device
  bitwise on 20791 points and no `.f64` in the PTX (a loud skip without a GPU); red first on the base and on the
  Float32 N = 40 body (F6's outputs). Not vacuous. One soft spot: the host-IR check reads
  `code_llvm(faddeeva_w_upper_reim, (Float32, Float32))` without `dump_module`, so it sees the helpers only while they
  inline (all `@inline` today); a helper that stops inlining takes its `double` out of the text the test reads.
- RV2-13 (Note, F6): three small edges, none on the kick's path. (a) `(Inf, Inf)` gives (0, 0) in Float32 and (NaN,
  NaN) in Float64, while the code's comment and the testset say the Float32 limit is "as the Float64 path" (the test
  reads `(Inf, 1)` and `(0, Inf)` only); 0 is w's limit, so the Float64 path is the odd one. (b) The public text
  says a Float32 argument takes "no Float64 operation"; the device's Float32 sin and cos in the reflection below the
  real axis hold two double multiplies (`faddeeva_w_approx_reim`'s kernel), and there the device differs from the host
  by up to 2 ulps of |w|. (c) The host-IR check's reach, above. Direction: say "above the real axis" where the claim
  is made, and pick one answer for `(Inf, Inf)` in both precisions.

### The rounding files on the integrated tree (brief item 5), read on a preview of it

F3 had not landed when RV2 had to start the two files to finish within the session; F1 and F3 were both rebased on
`main` `4fde59f` and merge without a conflict, so RV2 read the merge itself: the merge-tree of `c403476` and
`04d766f` = tree `17e596e`, exported, each file run under the driver on it (`probes/run_suite_tree.sh`, CPU on NUMA
node 1, 4 threads, CUDA active, the GPU shared with the coordinator's own runs; full logs in
`result/simplification_batch_s3_2026_12_12/RV2/`, git-ignored; excerpts `out/suite_rounding_float*_17e596e_excerpt.out`).
Against `main` once F1 landed (`b2d7f4d`), the tree differs in F3's files and in `2f63865`'s one-comment change to
`rounding_float64.jl` (diff --stat of `main` against the tree). F3 landed while the files ran (`1ef3091e`..`869b036d`,
`main` `e50a223`): the diff --stat of `main` `e50a223` against the tree, over `src`, `test`, `validation`, `ext` and
the manifests, is that one comment alone, so these are the integrated tree's readings.

| file | verdict | units | passed | failed / errored / broken | minutes | units expected / exactly-once violations |
|---|---|---|---|---|---|---|
| rounding_float64.jl | ok | 10 | 3384 | 0 / 0 / 0 | 22.5 (the judge 15.5 for 284 instances, CUDA active) | 36 with core.jl / 0 |
| core.jl beside it | ok | 26 | 406 | 0 / 0 / 0 | 4.8 | |
| rounding_float32.jl | ok | 6 | 3269 | 0 / 0 / 0 | 20.4 (the judge 16.2 for 284 instances, CUDA active) | 32 with core.jl / 0 |
| core.jl beside it | ok | 26 | 406 | 0 / 0 / 0 | 4.8 | |

The judge read 284 Float64 instances (2 on the CPU arm alone), none RED and none THREW; the only named sentences are
the phase-space reset's two (the protocol's turn rules) and the two case-L rings' "CPU against CUDA NOT RUN" (their
`:cpu` arm, now named by F1). The per-file counts against the earlier trees: F2's tree 3314 (10 units), F1's `503f993`
3370; the 14 more here come with F3's commits (the only difference in the rounding files' code).
In Float32 the same: 284 instances (2 on the CPU arm alone), none RED and none THREW, the same four named sentences;
F1's `c403476` read 3255, as did F2's tree; 14 more here, F3's. Not run by RV2 on the integrated tree:
`elements_tracking.jl`, the backend script, every other suite file, the gate (the coordinator's, after these leads).
