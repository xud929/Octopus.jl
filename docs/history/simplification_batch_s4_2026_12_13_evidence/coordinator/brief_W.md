# Unit W brief: the Float64 w(z) sized for Float64, the near-round Float64 calibration on the fixed w, the wide Float64 strong beam (2026-12-13)

You are unit **W** (effort xhigh). Read `briefs/common.md` beside this file first. Base `04d71c19`; wrapper
`.../bin/jl-W`; CPU on NUMA node 0 (`numactl --cpunodebind=0 --membind=0`, the GPU's node); you have priority on the GPU
for timing. Evidence dir: `docs/history/simplification_batch_s4_2026_12_13_evidence/W/`.

## The owner's answers you carry out (`docs/HANDOFF.md` section 8)

- **Answer 2 (RV2-1):** Johnson's term count sized for Float64 **and**, in the same change, the near-round Float64
  conditioning factor re-calibrated on the fixed w.
- **Answer 4, the wide Float64 strong beam:** measure, then decide in the session: a declaration by the census's rule
  with its row, or a documented limit; a rewrite of the near-axis kick only proposed.
- **Answer 3:** the Float32 w(z)'s prices are accepted (no change to the Float32 function: that is unit S's file half,
  for RV2-13's edges only).

## Read first

1. The third session's second review pass, `docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md`:
   RV2-1 (lines 47-103, the whole lead, with its probes `RV2/probes/rv2_w_cf_*.jl`, `rv2_cf_plus1.jl`,
   `rv2_w_instance_reach.jl`, `rv2_w_reach_rows.jl`, `rv2_near_round_cf_plus1.jl` and their `RV2/out/` outputs), RV2-3
   (line 162) and RV2-5 (line 202).
2. `docs/todo.md`, the rows "Johnson's continued fraction is not Float64-accurate at 20 <= |z| < 160 ..." and "A wide
   Float64 strong beam reads B outside every declaration"; unit F7's report
   (`.../simplification_batch_s3_2026_12_12_evidence/F7/report.md`, "Findings, not fixed" 2, probe `F7/probes/f7_read.jl
   Float64 2000 both bigbeam`).
3. `docs/theory/near_round_bassetti_erskine_switch.md` (the derivation of the outer edge
   eta_* = (8 C eps / 3)^(1/4) and its calibration section, which unit F7 made true for the current factors);
   `src/elements/strong_beam.jl` near `_near_round_conditioning_factor` (about line 1734) and
   `_declared_class(::GaussianStrongBeam)` (about line 1205); `src/math/SpecialMath.jl` (`faddeeva_w_upper_reim`,
   `_faddeeva_w_cf_reim`); `validation/near_round_gaussian_transition.jl` (its band check and floor).
4. Lessons (`docs/experiences.md`): "A calibration measured through an approximate function calibrates the
   approximation", "A unit that removes one of two merged causes re-reads the declaration that remains", "A B lives in
   a parameter range, not in a branch", "An edge read off a few scan points is not an onset", "One algorithm on both
   backends fixes their agreement, not their accuracy" (in "Small lessons of the simplification note's session").

## The work

1. **The term count (RV2-1).** Size `_faddeeva_w_cf_reim`'s term count for Float64 (nu + 1 measured 1.48 eps in the
   zone; or a refit of Johnson's constants if it is cheaper for the same accuracy: measure, choose, say why), keeping
   one function on both backends (the device evaluates it too: device IR, no dynamic call, host-device agreement on a
   grid). Measure on a grid covering every angle at 20 <= |z| < 160 and beyond (RV2's region grid at least), against the
   256-bit w, before and after; the cost per call in the zone (host, and the strong-beam turn on the GPU in Float64,
   co-tenants named). Add points of the zone, (46.3, 44.7) among them, to the suite's Float64 Faddeeva testset
   (`test/suite/elements_tracking.jl`, "The Faddeeva function both backends evaluate: one algorithm, Float64-accurate"),
   red first on the base; correct the docstring's accuracy claims to what you measured.
2. **The near-round Float64 calibration on the fixed w.** Re-run `validation/near_round_gaussian_transition.jl` on the
   fixed w (the third session read the observed Float64 outer factor 3.84 with nu + 1, red against the nominal 64 and
   the script's 0.25 floor). Re-calibrate the Float64 factor by the theory note's own convention ("conservative rounded
   calibration values") on the fixed w; the outer edge eta_* moves with C^(1/4) (64 -> 4 would halve it), so the blend
   region and both arms' kernels move: measure the switch's response and force errors across the new edge as the
   script does, on both arms (CUDA parity). Decide BigFloat's factor (it takes Float64's today: say whether it should
   keep 64 or follow; the 256-bit reference must stay the exact answer to the same problem). Keep Float32 as it is
   unless the script's Float32 band goes red (RV2-3: it does not locate the derivation's balance; report, do not
   re-derive Float32). Make the theory note's calibration section true (numbers, what each factor is measured on).
3. **Re-read the strong beam's declarations (RV2-5).** With w fixed and the switch moved, re-read the near-round
   declaration (`_declared_class(::GaussianStrongBeam)`, eta < 0.2, bound 1024 on px, py) by the census's rule over the
   set's near-round instances (both arms, every turn up to 3, 400 and 2000 particles) and F7's five beams from eta 0.08
   to 0.2: old and new bound, the guard kept unless a DENSE scan says otherwise; its `why` says the bound measures w's
   accuracy carried through the difference (RV2-5). A near-round row whose beam reaches the tails: add one to the
   instance set (a narrow strong beam, as `RV2/probes/rv2_w_reach_rows.jl` builds, so the reader's particles reach about
   6 sigma and w's zone), red first where it can be (it should read the base's w zone; if it reads green on the base,
   say so and keep it as a guard), its turns pinned in `_ROUNDING_ROW_TURNS` if below 3.
4. **The wide Float64 strong beam (F7's finding 2).** A 1 mm beam with kbb 1e-4 (the reader's particles at about 0.1
   sigma) reads B in Float64 at every eta from 0.01 to 0.8 (3.0 to 31.9 of the bound, px, y, py, pz), kbb 1e-6 alike,
   kbb 1e-8 B only at eta <= 0.1; Float32 at most 0.09. First measure where the digits go: the Faddeeva difference's
   terms against the kick near the axis (|z| small, the two terms of `A (w(z1) - B w(z2))` against their difference),
   the coordinates' scales (is it the kick's absolute error on a tiny px scale?), whether your step 1 or 2 moves it,
   and its dependence on kbb, eta, beam size and N. Then decide by the owner's answer 4: **a declaration** (a cause of
   its own on the strong beam: guard measured densely in the quantity the B depends on, bound by the census's rule, its
   row in the set) **or a documented limit** (the regime named in the kernel's docstring and the theory note, a beyond
   row kept out of the set as an undeclared witness, as the 10 mrad pitched-frame rows are in
   `_rounding_declaration_beyond_rows`). If a rewrite of the near-axis kick (e.g. a series or a Taylor form of the
   difference near the axis) would remove the B, write it up as a proposal with its expected gain; do not make it.
5. **Neighbour audit of your change.** The Faddeeva function's other callers (`grep -rn 'faddeeva_w' src ext validation
   test`), the ForwardDiff rule (unit S's; your w change moves its primal: say so to the coordinator if S's test
   numbers move), `validation/faddeeva_bigfloat.jl`, `validation/tracking_backend_consistency.jl` (the strong-beam
   instances), the strong-beam kick fingerprint (`validation/strong_beam_kick_fingerprint.jl`, F4's: a moved w moves
   it: record old and new).

## Checks

`only=rounding_float64` and `only=rounding_float32` WHOLE on your final tree (read the accounting), `only=elements_tracking`,
`only=cuda_validation` if it reads the strong beam (check), `only=core`; `validation/near_round_gaussian_transition.jl`
(both precisions, CUDA active) green; `validation/faddeeva_bigfloat.jl`; the backend script's strong-beam instances. Commit
subject e.g. `fix(math): the float64 faddeeva continued fraction sized for float64, the near-round factor re-calibrated on
it`. Your FINAL MESSAGE is your report. Stop and report after about five hours in any case.
