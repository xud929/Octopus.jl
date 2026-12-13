# Unit S report (simplification batch, fourth session, 2026-12-13)

Branch `worktree-agent-af2f1b9e03eea7ec5`, rebased onto main `7fa7721f` (W, then D). It holds 12 commits, `60c85020..999b8340`. I stopped at the five-hour mark (06:46).

**What is still running:** `rounding_float32` and `elements_tracking` on the final commit `999b8340`. They run from `/tmp/claude-octopus-sb4/S/wtfinal` (background task bc1fo82v6, depot sb4-S2). Their logs will land at `result/simplification_batch_s4_2026_12_13/S/suite_rounding_float32_999b8340.out` and `suite_elements_tracking_999b8340.out`. Read their accounting before calling the tree green. The worktree `wtfinal` can be removed once they end.

## Commits, oldest first
1. `60c85020` fix(rounding): one moved turn pin costs one red, not the whole rounding file (RV2-11).
2. `6d671201` fix(forwarddiff): the Faddeeva dual rule forms w'(z) without the cancellation at large |z| (RV2-2).
3. `fba7befe` fix(faddeeva): RV2-13 (a), (b) and (c).
4. `1873e309` test(forest-ruth): the source tripwire reads every code occurrence (RV2-4).
5. `c57940d8` fix(strong-beam): the near-round moments' series sized to the precision (small observation (6)).
6. `376e5f50` fix(rounding): the reader's number printing (small observation (7)).
7. `f1441b0b` fix(solenoid): first decision, the multipole solenoid as a documented limit.
8. `c29bc936` docs(forwarddiff): RV3-11, the seam numbers.
9. `100d088e` fix(solenoid): RV3-13 and RV3-14.
10. `b896a66f` fix(solenoid): RV3-17, the bound split on |ks|.
11. `5fcd69f0` docs(history): my tests re-run after W landed.
12. `999b8340` docs(rounding): the merged beyond-rows docstring after D.

Evidence for every item is in `docs/history/simplification_batch_s4_2026_12_13_evidence/S/{probes,out}`.

## What changed, with measurements

**1. RV2-11 (one moved pin).**
- `_rounding_instance_set(T; labels)` returns `(rows, moved, stale)`. A moved row stays in the set at min(pinned, derived) turns.
- `_rounding_instances` still refuses moved pins, so the validation scripts keep that behaviour, with the same message.
- The suite's cache (`rounding_suite_set`) reads the reporting form. The judge prints a MOVED line per row. The turns testset is red by name for each moved row and each stale table label. The labels testset rebuilds through the reporting form.
- Red on the base: RV2's run, 6 of 6 blocks errored.
- Green with F4's planted defect (`out/s_pin_prelude_f32_fix.out`, 24 min, CUDA active): judge 1164/1164 (291 rows, the 7 moved rows judged at 1 turn), declarations 81/81, widening 24/24, routes 584/584, labels 1194/1194. The turns block is red on exactly the 7 rows (7 failures), plus one expected error from its own refusal probe.

**2. RV2-2 (the dual rule).** The new `_faddeeva_dw` in `ext/OctopusForwardDiffRules.jl` picks its form by |z|:

| Region | Form |
|---|---|
| \|z\| < 1 | the identity -2zw + 2i/sqrt(pi) (kept: it is accurate there) |
| up to \|z\|² = 45 (Float64) / 25 (Float32) | derivative of Weideman's form at N = 48, coefficients from the existing 512-bit generator at load |
| above that | the asymptotic series of w' |
| below the real axis | the reflection's own derivative |

- A plain Float32 argument is formed in Float64 and rounded. Nested duals use their own type. Above |z| = 1 the derivative does not depend on W's term counts.
- I chose r0 = 1 for the identity by measuring the kick's Jacobian. With the new forms everywhere, the Float64 Jacobian read 2 to 3 times the base's at eta ≥ 0.2 (`out/s_dw_jacobian_ab_*.out`).
- Against the 256-bit w' (`out/s_dw_rule_{base,after}_*.out`):
  - Upper half plane, |z| from 1e-3 to 1e4: Float64 at most 6.65 eps (base 2.5e8), Float32 0.49 (base 1.9e8).
  - RV2's beam grid: Float64 6.3 to 8.6 eps (base 155 to 2.1e5).
  - Second derivatives: 12.8 / 6.7 eps (base 1.5e12 / 1.6e12).
  - Kick Jacobian at eta 0.001: 82535 → 10300 eps; at or below the base at every eta.
- New testset: w' within 16 / 1 eps (Float64 / Float32), w'' within 32 / 16. Red on the base (4 of 4 failed), green after.
- RV3-11 (`c29bc936`): the comment now states RV3's seam readings (8.6 / 20.4 eps Float64, w'' 8.8 Float32). The test also reads the |z| = 1 seam rings, 506 points in all.
- After W landed (`out/s_dw_rule_rebased_w_*`): upper half plane ≤ 6.26 eps; Jacobian at eta 0.001 → 8061; test grid w' 6.1 / 0.45, w'' 15.3 / 6.4 eps. All inside the stated numbers and the test's bounds.

**3. Solenoid.** The final decision, after RV3-13/14/17, measured on 1432 band instances plus 468 length instances, both precisions and arms, N 2000, every turn to 3 (`out/s_solenoid_band_summary.out`, `out/s_solenoid_lengths_summary.out`):
- The cause covers `N == 0 || nst == 1`.
- The band is asymmetric: 0.13 rad below pi to 0.16 above, where the plain solenoid read A at at most 1.00 outside.
- The bound is split on |ks|, because readings follow ks, not L:

| \|ks\| (per m) | Worst reading, Float64 / Float32 (ulps) | Old bound | New bound |
|---|---|---|---|
| up to 8.5 | 404 / 279 | 1024 | 2048 |
| 8.5 to 140 | 3012 / 3008 | 1024 | 16384 |
| above 140 | undeclared, documented limit (0.03 m reads 4103) | — | — |

- At nst ≥ 2 a solenoid with multipoles stays a documented limit: B from 1 to 1.5 rad per step, growing with nst (`out/s_solenoid_scan_summary.out`).
- Six Float32 instances at nst 1 just above the band (3.32 / 3.34 rad; x up to 1.09, px 1.08) are documented and stay red.
- New set rows: L 0.3 at 3.02, L 0.8 at 3.30, L 0.1 at pi (plain and with a quadrupole at nst 1), RV3-13's magnet, and a 3.35 outside row in place of 3.3.
- New beyond rows: the nst-2 multipole magnet at 3.14, and L 0.03 at pi.
- In D's witness table: two entries, one per cause.
- CPU-against-CUDA bounds stay (nothing, nothing).
- Red first:
  - RV3-13's magnet: green on the base, red on 1b808792, green now.
  - Plain L 0.8 at 3.25 / 3.26 rad: red on the base and on 1b808792 (Float64, 2000 particles), green now.
  - L 0.1 at pi: red on both (over 1024), green now.
  - The split: a planted 1000-eps defect on L 2 at 3.14 passed under 4ca610d3's single 16384 bound and is red now (2650 ulps > 2048).
  - Files: `out/s_solenoid_rv3_*.out`, `out/s_solenoid_split_*.out`.
- The bounds tripwire on the final tree: short cause 16384 against the rule's 16384 (3228 ulps); long cause 2048 against the rule's 1024 (226 ulps).

**4. RV2-13.**
- (a) w(Inf, Inf) now returns (0, 0) in Float64. This is a one-line guard in W's `_faddeeva_w_cf_reim`; it survived the rebase. Red on the base (NaN), tested in both precisions.
- (b) The "no Float64 operation" claim is now scoped to above the real axis, in the `faddeeva_w_approx_reim` docstring, the section comment and `docs/public_api.md`.
- (c) The host-IR check now reads the IR of every method the optimized code invokes, transitively. `dump_module = true` does not help: a non-inlined helper shows only as a `declare` there. Red first: a helper planted `@noinline` with a double operation is missed by the old check and caught by the new one (`out/s_ir_closure.out`).

**5. RV2-4.** The Forest-Ruth tripwire now parses every src file and checks every `_FR_*` occurrence against an allow-list: the definitions, the helper's two conversions, and four Float64 guard quantities. Stale allow-list entries are red too. The old pattern caught 1 of RV2's 8 synthetic spellings, the new scan 8 of 8 (`out/s_fr_tripwire.out`). Green 36/36.

**6. Near-round moments series.**
- Float32 and Float64 (and their duals) keep their term counts. Any other precision uses a count sized to it (77 terms at 256 bits).
- Bitwise unchanged: the moments' hash is a5b57355c06286d0 and the kick's hash f0012084cdcafd70 on both trees.
- At 256 bits the moments move from 2^-58.5 to 2^-252.6 relative error. Inside the set's references (F1's probe), m1 moves from 2^-60.9 to 2^-252.4.
- New test: red on the base (9 of 14), green now.

**7. The reader's printing.** `_rounding_fmt` goes through the correctly rounded decimal (`Base.Ryu.writeexp`): 1.3e-73 now prints as "1.3e-73", every other value prints as before. The judge's DECLARED line uses the same helper. No verdict reads these strings.

## Suite runs
- 999b8340 (final): `rounding_float64` ok, 25.0 min, 12 units / 3753 passes; core 26 / 406; accounting 38 units, 0 exactly-once violations; CUDA active. `rounding_float32` and `elements_tracking` still running.
- Earlier trees:
  - b452b492: core 26/406 (exactly-once 0); `elements_tracking` 136 units / 8081 passes (162 expected, 0 violations, 23.2 min); `rounding_float32` 6 / 3359 (32 expected, 0 violations, 20.9 min).
  - `rounding_float64`: green on 1b808792 (11 / 3498), on 4ca610d3 and on 17b8f071 (37 expected, 0 violations each).
  - The first `rounding_float64` run on b452b492 was killed by an outside SIGTERM after 3 min. Its orphaned workers were mine; I stopped them.
- After the rebases: my testsets extracted green on W's main (`out/s_green_rebased_w.out`): dual rule 4/4, Float32 Faddeeva 23/23, elliptical kick 1/1, moments 14/14, Forest-Ruth 36/36.
- No CUDA-hidden run: no check I added reads a CUDA result, and the solenoid causes state no CPU-against-CUDA bound.

## Other units' files I touched (minimal)
- W's `SpecialMath.jl`: the one-line Inf guard.
- D's `_rounding_declaration_beyond_rows` (two rows and their docstring items) and D's witness table (the solenoid entries).
- Merge resolutions in the rebase: D's version of the judge's DECLARED line with my printing helper; D's removal of the Float32 face entry kept.
- D's `rounding_suite_declarations` and `rounding_suite_declared_bounds` print lines still use `round(...; sigdigits)`; left alone to avoid a merge conflict.

## Proposal (not made)
The multipole solenoid's Strang loop could carry the kinetic momenta across the steps and merge adjacent half rotations. That leaves nst + 1 rotations and 2 edge conversions per pass instead of 2·nst and 4·nst. I expect it to roughly halve the rounding count: B at nst 2 would read A, nst 8 still about 3 times X. It needs measuring before anything is proposed for a declaration change.

## Findings not fixed
- `_near_round_moments_3_11` has the same fixed 25-term count for a BigFloat q. Reproduction: the same probe pattern as `s_moments_fingerprint.jl`, calling that function.
- The todo row's literal solenoid, `SolenoidSpec(L=0.8, ks=15.7, kn=(0,0.2), nst=2)`, is at 1.57 rad per body step by `_solenoid_step_angle`, not 3.14. Shown in `out/s_solenoid_guard_*.out`.
- `docs/design/rounding_simplification.md` and `docs/todo.md` still describe F4's refusal, the solenoid band at 0.1 rad / 1024, and the old dual rule. They are the coordinator's files to update.
