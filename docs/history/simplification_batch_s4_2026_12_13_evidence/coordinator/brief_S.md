# Unit S brief: the solenoid with a multipole and the small ones (2026-12-13)

You are unit **S** (effort high). Read `briefs/common.md` beside this file first. Base `04d71c19`; wrapper
`.../bin/jl-S`; CPU on NUMA node 1 (`numactl --cpunodebind=1 --membind=1`); the GPU shared (unit W times on it first).
Evidence dir: `docs/history/simplification_batch_s4_2026_12_13_evidence/S/`.

## The owner's answers you carry out (`docs/HANDOFF.md` section 8)

- **Answer 6:** RV2-2 (the dual rule's derivative for large |z|), RV2-11 (a row off its pin named red while the rest
  are judged) fixed. (RV2-10 is unit D's.)
- **Answer 4, the solenoid with a multipole:** measured, then decided in the session: a declaration by the census's rule,
  or a documented limit; a kernel rewrite only proposed.
- **The third session's small observations** (the row "Small observations of the simplification batch's third session"
  in `docs/todo.md`): the ones named below, each with a clear engineering default. Items (1), (2), (5), (8) stay
  carried (they shape the set's carriers, or are notes): do not change them.

## Read first

1. `docs/todo.md`, the rows "A solenoid with a multipole reads beyond the solenoid declaration's bound ...", "The
   Faddeeva function's ForwardDiff rule loses digits as |z| grows", "One row off its pinned turns hides every judgement
   of its rounding file", "Small observations of the simplification batch's third session".
2. `docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md`: RV2-2 (line 107), RV2-4 (line 187),
   RV2-11 (line 257), the F6 section's RV2-13 (lines 646-706), "F2 landed ..." item (2) (line 601: the solenoid); unit
   F2's report finding 2 and unit F7's report finding 3 (`F2/report.md`, `F7/report.md`; probes `F2/probes/f2_read.jl
   <T> <N> scan:solenoid`, `F7/probes/f7_read.jl <T> 2000 cpu solenoid`).
3. `src/elements/solenoid.jl`'s `_declared_class` (about line 456); `ext/OctopusForwardDiffRules.jl`;
   `src/math/SpecialMath.jl`'s Float32 functions and their testset in `test/suite/elements_tracking.jl` ("The Float32
   Faddeeva function in Float32 arithmetic ..."); `src/contracts/rounding_reader.jl`'s pin check (about line 1602) and
   `test/suite/common.jl`'s `rounding_suite_instances` (about line 388); the Forest-Ruth tripwire
   (`test/suite/elements_tracking.jl`, "The Forest-Ruth coefficients are one set consistent in the working precision
   ...", about line 6302); `src/elements/strong_beam.jl`'s `_near_round_moments_0_6` (about line 1774).
4. Lessons (`docs/experiences.md`): "An edge read off a few scan points is not an onset", "A B lives in a parameter
   range, not in a branch", "Reading the primal can delete a derivative", "A cheaper derivative route is checked on
   second derivatives too", and in "Small lessons of the rounding simplification batch's first session": "A stopping
   rule relative to the sum never holds when the sum is zero".

## The work, in this order (stop at five hours and list what remains)

1. **RV2-11: one moved pin costs one red, not the file.** F4's check makes `_rounding_instances` throw when any row's
   derived turns differ from its pin, so every testset of that rounding file errors at its first read of the set. Keep
   the refusal for the validation scripts; in the suite, build the set with the moved pins reported (the turns testset
   red by name per moved row, each moved row judged at its pinned turns or skipped loudly, the rest judged as usual).
   Red first: plant F4's synthetic defect (`RV2/probes/rv2_pin_hides_prelude.jl`) and show the rest of the file judged.
2. **RV2-2: the dual rule's derivative without the cancellation.** `faddeeva_w(::Complex{Dual})` forms
   dw = -2 z w + 2i / sqrt(pi), which cancels as |z| grows (155 to 605 eps at eta >= 0.2, 2.1e5 at eta 0.001; the kick's
   Jacobian 8.3e4 eps at eta 0.001). For large |z| form w' from the asymptotic form's own derivative (or the continued
   fraction's), keeping the exact formula where it is accurate; measure the rule against the 256-bit w'(z) on RV2's beam
   grid and a region grid (both precisions), before and after; the kick's Jacobian by ForwardDiff before and after;
   check second derivatives (a dual of duals) still work. A test of the rule's accuracy (none exists), red first. Unit
   W changes the Float64 w's continued fraction (the rule's primal): your derivative must not depend on its term count;
   say if your numbers move after W lands.
3. **The solenoid with a multipole (F2's finding 2, F7's finding 3).** `SolenoidSpec(L = 0.8, ks = 15.7, kn = (0.0,
   0.2), nst = 2)` (inside the guard, within 0.1 rad of pi per step) reads px 1572 (Float64) and 2685 (Float32) against
   the declaration's 1024; a 4 m solenoid with kn (0, 0.2), nst 2 reads B outside F2's band on x, px, y, py (Float64 at
   3.25 to 3.5 rad per step, Float32 from 2.9); a Float32 solenoid at 2.0 rad per step reads y 1.05 (RV2), undeclared;
   a 6 m solenoid without kn reads A everywhere. Measure densely (rad per step, kn strength and order, L to 6 m, nst,
   both precisions, both arms, N 2000, every turn to 3) and decide: a cause for a solenoid with multipole content (its
   guard and its coordinates, x and y included where they read B, its bound by the census's rule) or the declaration
   kept to the plain solenoid with the multipole case documented as a limit and its beyond rows kept out of the set.
   Rows and witness entries for what you declare; red first.
4. **RV2-13, the Float32 function's small edges.** (a) `(Inf, Inf)`: one answer in both precisions (0 is w's limit;
   the Float64 path gives NaN: the Float64 function is unit W's file half, so make that one-line change minimal and say
   so), with the testset reading `(Inf, Inf)`; (b) where the docstring and `docs/public_api.md` say a Float32 argument
   takes "no Float64 operation", say "above the real axis" (the device's Float32 sin and cos in the reflection below it
   hold two double multiplies; device differs from host by up to 2 ulps of |w| there); (c) the host-IR check reads
   `code_llvm(...; dump_module = true)` (or equivalent) so a helper that stops inlining stays in the text it reads.
5. **RV2-4: the Forest-Ruth source tripwire.** Derive it from the helper's callers (every order-4 branch calls
   `_forest_ruth_coefficients`) or widen the predicate to any code occurrence of `_FR_[DK][12]` outside the helper with
   an allow-list of the Float64 regime and guard quantities; show it catches RV2's synthetic spellings
   (`RV2/out/rv2_fr_tripwire.out`) and passes `src/` today.
6. **Small observation (6): `_near_round_moments_0_6`'s q <= 2 series stops at 25 terms even in BigFloat** (m1 4.7e-19
   from the closed form inside the round sub-line's 256-bit reference; `F1/probes/f1_round_series.jl`). Size the series
   to the precision (a stopping rule with an absolute floor and an exact-zero exit, the lesson), Float32 and Float64
   bitwise unchanged (show it: the strong beam's pins and the kick fingerprint); the 256-bit reference then exact to
   its precision. This is unit W's file: change that function alone.
7. **Small observation (7): the reader prints values like 1.2999999999999999e-73.** Print the reader's numbers with a
   fixed number of significant digits (find the printing sites; no verdict may change).

## Checks

`only=rounding_float64` and `only=rounding_float32` WHOLE on your final tree (item 1 and 3 touch them; once with
`CUDA_VISIBLE_DEVICES=` as well if your solenoid declaration states a CPU-against-CUDA bound), `only=elements_tracking`,
the suite file holding the ForwardDiff tests (find it), `only=core`. Commit per item. Your FINAL MESSAGE is your report.
Stop and report after about five hours in any case.
