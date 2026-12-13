## Unit D report (rounding simplification batch, fourth session, 2026-12-13)

**The final head is 2d619513. It is ready for integration.** The branch `worktree-agent-a264566ab4ea48d03` was rebased onto main de6813f7 (W's landing) with no conflicts. W's witness entry and its strong-beam rows are kept. Nothing was pushed, `main` was not written, and no ledger files were edited.

### Commits (oldest first, all on de6813f7)
- 56c13f59 fix(contracts): five of the six items: survival judged at the read's turns, the translation bound scaled by envX, the pitched frame and curved element re-derived, the face cause removed, the kicked quarter turn made a documented limit
- e77db998 fix(contracts): survival read on the magnet as the line tracks it (its misalignment included); the translation now names px and py
- ada71a6a fix(contracts): the pitched cpu-against-cuda bound scaled by ulp(sin pitch), declared only from a pitch sine of 2^-14
- 7d7eb3b0 docs(history): probes and outputs
- 723322a1 fix(contracts): lines holding a pitched magnet stay judged by G with the bound as a floor; the scaled exact branch tested; kick edge
- 49e84d64 fix(contracts): the kicked body's limit stated by total angle per pass and step count
- 2d619513 docs(elements): py in the many-steps regime measured; suite records

### Changes and decisions, with measurements
1. **Float32 face cause removed.** On the base tree it bounded nothing in Float32 (members_base.out). On the new tree all 10 Float64 and 9 Float32 causes bound a reading. The one instance it covered (the backlog's faced bend tilted 0.3) still has z bounded by the misaligned-curved-element cause (mce).
2. **Translation bound scaled.** The new `DeclaredClass` keyword `exact_scaled` makes the limit b·max(envX, 1). The bound stays 4096; coordinates are now x, px, y, py.
   - Census on beams that survive: x/y worst 521/462 (scan) and 597/680 (octupole set at 1 cm, N 400).
   - px reads B on a 2 m quad with k1 2.5 from 0.1 mm offset (1.2 to 5.2 times the old bound; px at most 295/334).
   - F7's finding 1 was a dying beam: survival was checked on the bare magnet, and the beam died at turn 2. Survivors reach envX ≤ 1.57. The why text says so.
   - Reader-level red-first test of the scaled branch: y moved 32768 ulps is green with the note "4096 x max(envX 58.0, 1) = 238000". y moved 2^24 is red. With scaling disabled, 32768 is red.
3. **RV2-10: declarations gated on survival at the turns a row is read** (up to 3).
   - Survival is checked through the `_ROUNDING_SURVIVAL` hook on the magnet as tracked, misalignment and tilt wraps included.
   - The RV2-10 sbend at N 2000 is red on the base (x 79.6 > 64) and green on the new tree.
   - F7 survival: 0.166 bare at turn 2, Inf when wrapped.
   - Section 6.3 wording: "survival is read through one hook on the magnet as tracked (wrap included) by the set's turns and every lattice-magnet guard, over the turns judged, up to 3."
4. **RV2-12: pitched frame.**
   - CPU-against-CUDA: worst 3348 (Float64) / 3582 (Float32), giving 16384. It is scaled by q = ulp(sin pitch)/ulp(R(0.01)) and declared only when q ≥ 2^-7 (a pitch sine of 2^-14).
   - Exact: worst 6179 / 7801, giving 32768 (was 8192).
   - Base G was red with envT 0 on 5 of 70 Float64 instances and 1 Float32 instance.
   - Beyond 10 mrad the readings grow to 1.2e4 / 1.4e4 at 40 to 70 mrad, so 10 mrad is now a documented limit.
   - Planted px defect on a single element: caught at 256 ulps at pitches 1e-6 and 1e-4, at 4096 at 1e-3, but not below 16384 at 10 mrad.
   - Coordinator's Major (lines read G NOT JUDGED): fixed with option (a), a per-coordinate floor, bound = max(32·max(envT, 1), floor). FODO witness: NOT JUDGED on 2f3f04b6; on the new tree it is judged and the plant is caught at 1e-4 (k 4096) and 1e-3 (k 8192). At 1e-3, k 4096 falls within the 2048 floor's reach, so the test uses 8192. Unplanted runs are green.
5. **Quarter turn per step.**
   - Kicked bodies stay outside the declaration as a documented limit: the band reaches 4.4e4 to 5.4e5 ulps, which would need a bound of 2^21 to 2^22.
   - The guard is narrowed to curved bodies with N = 0 and NC = 0 turning ≥ 1.56 rad per pass. Its bounds are unchanged: cc (32768, 32768), exact (65536, 32768).
   - Limit stated by total angle and step count: below 32 steps, more than about 3 rad per pass is B. Up to 4 rad per pass reads A (≤ 0.74). 6 rad with 24 steps reads 0.98 / 1.00. 12.4 rad reads 1.11 to 1.22 (Float64) and 1.02 to 2.29 (Float32).
   - "More steps" is dropped as the remedy.
   - py past the many-steps edge is measured at A ≤ 0.24, so it is not added. The reviewer's 76.8 rad/pass body is beyond the limit.
   - The beyond row (F2, `SBendSpec(L=1, h=b0=6.282, k1=0.1, nst=2)`) reads B and is undeclared.
6. **Small observation (10):** the 400-particle Float64 worst is 5690 to 6647 (rule 32768). The bound stays at 65536 (2× the rule). There is no new reading at the Float32 many-steps edge of 20.

### Moved bounds and pins (Float64, Float32)

| Cause | Before | After |
|---|---|---|
| Pitched exact | 8192 | 32768 |
| Pitched cc | none | 16384, scaled by the quantum, with line floor |
| Translation | absolute 4096 | 4096·max(envX, 1); px and py added |
| mce | (8192, 8192) | (16384, 65536); Float32 read 15200 on a 3 m bend |
| Face cause | present | removed |
| Quarter-turn guard | — | narrowed |

- Row turn pins: F7 quad 1, RV2-10 sbend 2, px quad 2.
- New rows: F7 quad, RV2-10 sbend, px quad, RV2-12 sextupole pitched 10 mrad, stepped gradient bend at 3 rad in 8 steps, and two added offset-only sbends. One new beyond row (F2).
- The bounds tripwire now credits every cause naming a coordinate with that coordinate's readings, and a new check requires every cause to bound something.

### Suite runs (`only=`, pinned to node 1, the jl-D wrapper)
- **Final, rebased 2d619513, CUDA active:** rounding_float64 12 testsets / 3670 passes, rounding_float32 6 / 3467, core 26 / 406. 44 units expected, 0 exactly-once violations, 0 fail or error. 24.9 min. Log: result/simplification_batch_s4_2026_12_13/D/suite_cuda_rebased_2d619513.out.
- 93ed1fa3, CUDA: 44 units, 0 violations, 25.5 min. No CUDA: 44 units, 0 violations, 23.2 min (broken/skips 3/4/1).
- 8b0be643, CUDA: elements_tracking 134 / 8042 plus the rounding files, 178 units, 0 violations, 28.6 min. No CUDA: 25.1 min, green.
- 2f3f04b6, CUDA rounding_float64: 3596 passes but voided, because I edited the tree mid-run (one exactly-once violation, "changed on disk").
- Extracted unit-D testset on the final logic: 58/58.

### What did not run
- The no-CUDA run on the rebased head. The rebase had no conflicts; the no-CUDA run was last green on 93ed1fa3.
- elements_tracking after the rebase.
- The full gate; the session gate covers it.
- d_backend.jl (the backend script's misaligned instances on GPU).

### Proposals (kernel rewrites, not made)
- `_lattice_bend`: a per-particle form free of cancellation across the quarter turn for kicked bodies.
- The pitched exit face's O(sin pitch) momentum term formed as a small quantity. This would remove the quantum and both pitched bounds.
- The frame change around a curved body done as small rotations (mce).
- The translation's px steering formed analytically.

### Findings not fixed, with reproductions
- The reader says "256-bit reference failed its verification: nothing verified" when the reference keeps no particle, which misleads. Reproduce with a 3 m quad pitched 10 mrad, or translated strong quads at ≥ 1 mm read at bare turns.
- In Float32 the pitched frame is declared on offset-only curved frames because of a spurious pitch sine; Float64 does not declare it.
- A wrapped line's survival reads its members bare.
- The translation's py tripwire reading of 4712 / 6671 comes from the pitched y-sextupole (merged; covered by the pitched 32768).
- The survival-edge bisection calls `_lattice_survives` directly instead of going through the hook.

Evidence (probes, scripts, trimmed outputs) is in docs/history/simplification_batch_s4_2026_12_13_evidence/D/{probes,out}. Full outputs are in result/simplification_batch_s4_2026_12_13/D/.
